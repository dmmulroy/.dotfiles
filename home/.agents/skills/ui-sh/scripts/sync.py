#!/usr/bin/env python3
"""Mirror every ui.sh MCP resource into ../resources for offline use.

Run on a machine with ui.sh access (UIDOTSH_TOKEN in the environment):

    python3 scripts/sync.py            # refresh resources/ and assets/
    python3 scripts/sync.py --check    # exit 1 if the server has changed

What it does:
  1. resources/list, then fetches each resource and every uidotsh:// link
     found inside them (uidotsh_fetch tool), until nothing new turns up.
  2. Rewrites uidotsh://<path> links to relative paths of the local copies
     (resources/<path>.md), so markdown links work offline.
  3. Downloads the ideas picker script to assets/ui-picker.js.
  4. Writes resources/manifest.json (URI, file, sha256, server description).

SKILL.md is hand-written: after a sync, check it still routes to every
top-level resource in manifest.json (the script prints new and removed ones).

Skipped: the server's older `/ui` umbrella skill (uidotsh://ui and ui/*), an
earlier copy of the same workflows and guidelines that the current top-level
resources replace.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import shutil
import sys
import tempfile
import urllib.request

MCP_URL = "https://ui.sh/mcp?agent=pi"
PICKER_URL = "https://ui.sh/ui-picker.js"
USER_AGENT = "dotfiles-ui-sh-sync/1.0"
SKILL_DIR = pathlib.Path(__file__).resolve().parent.parent
def skipped(path):
    return path == "ui" or path.startswith("ui/")


LINK = re.compile(r"uidotsh://([A-Za-z0-9_./-]+?)(#[A-Za-z0-9_-]+)?(?=[\s)\]`'\"|,;:]|\.(?:\s|$)|$)")


class Mcp:
    def __init__(self, token):
        self.token = token
        self.session = None
        self.next_id = 0
        self.call("initialize", {
            "protocolVersion": "2025-06-18",
            "capabilities": {},
            "clientInfo": {"name": "ui-sh-sync", "version": "1"},
        })
        self.call("notifications/initialized", notify=True)

    def call(self, method, params=None, notify=False):
        body = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            body["params"] = params
        if not notify:
            self.next_id += 1
            body["id"] = self.next_id
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
            "Authorization": "Bearer " + self.token,
            "User-Agent": USER_AGENT,
        }
        if self.session:
            headers["Mcp-Session-Id"] = self.session
        request = urllib.request.Request(MCP_URL, json.dumps(body).encode(), headers)
        with urllib.request.urlopen(request, timeout=60) as response:
            self.session = response.headers.get("Mcp-Session-Id") or self.session
            raw = response.read().decode()
        if notify:
            return None
        messages = [json.loads(raw)] if raw.lstrip().startswith("{") else [
            json.loads(line[5:]) for line in raw.splitlines() if line.startswith("data:")
        ]
        for message in messages:
            if message.get("id") == body["id"]:
                if "error" in message:
                    raise RuntimeError(f"{method}: {message['error']}")
                return message["result"]
        raise RuntimeError(f"{method}: no response in {raw[:200]!r}")

    def fetch(self, path):
        result = self.call("tools/call", {"name": "uidotsh_fetch", "arguments": {"uri": "uidotsh://" + path}})
        text = "\n".join(part.get("text", "") for part in result.get("content", []) if part.get("type") == "text")
        if result.get("isError"):
            raise LookupError(text)
        return text


def crawl(mcp):
    listed, cursor = [], None
    while True:
        result = mcp.call("resources/list", {"cursor": cursor} if cursor else {})
        listed += [resource for resource in result["resources"] if not skipped(resource["uri"])]
        cursor = result.get("nextCursor")
        if not cursor:
            break
    queue = [resource["uri"] for resource in listed]
    texts, missing = {}, {}
    while queue:
        path = queue.pop(0)
        if path in texts or path in missing or skipped(path):
            continue
        try:
            texts[path] = mcp.fetch(path)
        except LookupError as error:
            missing[path] = str(error)
            continue
        queue += [match.group(1) for match in LINK.finditer(texts[path])]
    return listed, texts, missing


def rewrite_links(path, text, known):
    here = pathlib.PurePosixPath("resources", path).parent

    def replace(match):
        target, anchor = match.group(1), match.group(2) or ""
        if target not in known:
            return match.group(0)
        return os.path.relpath(f"resources/{target}.md", here) + anchor

    return LINK.sub(replace, text)


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read()


def build(staging, listed, texts, missing, picker):
    descriptions = {resource["uri"]: resource.get("description", "") for resource in listed}
    manifest = {
        "source": MCP_URL,
        "top_level": [resource["uri"] for resource in listed],
        "missing_links": missing,
        "resources": [],
    }
    for path in sorted(texts):
        content = rewrite_links(path, texts[path], texts).rstrip("\n") + "\n"
        file = staging / "resources" / f"{path}.md"
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content)
        manifest["resources"].append({
            "uri": "uidotsh://" + path,
            "file": f"resources/{path}.md",
            "sha256": hashlib.sha256(texts[path].encode()).hexdigest(),
            "description": descriptions.get(path, ""),
        })
    (staging / "resources" / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (staging / "assets").mkdir(parents=True, exist_ok=True)
    (staging / "assets" / "ui-picker.js").write_bytes(picker)
    return manifest


def load_manifest(directory):
    try:
        return json.loads((directory / "resources" / "manifest.json").read_text())
    except FileNotFoundError:
        return {"top_level": [], "resources": []}


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true", help="report changes without writing; exit 1 if any")
    args = parser.parse_args()

    token = os.environ.get("UIDOTSH_TOKEN")
    if not token:
        sys.exit("UIDOTSH_TOKEN is not set (the ui.sh MCP token)")

    listed, texts, missing = crawl(Mcp(token))
    picker = download(PICKER_URL)
    old = load_manifest(SKILL_DIR)
    old_hashes = {entry["uri"]: entry["sha256"] for entry in old["resources"]}

    with tempfile.TemporaryDirectory() as tmp:
        staging = pathlib.Path(tmp)
        new = build(staging, listed, texts, missing, picker)
        new_hashes = {entry["uri"]: entry["sha256"] for entry in new["resources"]}
        added = sorted(set(new_hashes) - set(old_hashes))
        removed = sorted(set(old_hashes) - set(new_hashes))
        changed = sorted(uri for uri in new_hashes if uri in old_hashes and new_hashes[uri] != old_hashes[uri])
        old_picker = SKILL_DIR / "assets" / "ui-picker.js"
        picker_changed = not old_picker.exists() or old_picker.read_bytes() != picker

        print(f"{len(new_hashes)} resources ({len(listed)} top-level); "
              f"{len(added)} added, {len(removed)} removed, {len(changed)} changed; "
              f"picker {'changed' if picker_changed else 'unchanged'}")
        for label, uris in (("added", added), ("removed", removed), ("changed", changed)):
            for uri in uris:
                print(f"  {label}: {uri}")
        for uri, error in missing.items():
            print(f"  linked but not found: uidotsh://{uri} ({error[:80]})")
        new_top = set(new["top_level"]) - set(old["top_level"])
        gone_top = set(old["top_level"]) - set(new["top_level"])
        for uri in sorted(new_top):
            print(f"  NEW top-level resource, add it to SKILL.md: {uri}")
        for uri in sorted(gone_top):
            print(f"  REMOVED top-level resource, drop it from SKILL.md: {uri}")

        dirty = bool(added or removed or changed or picker_changed)
        if args.check:
            sys.exit(1 if dirty else 0)
        for name in ("resources", "assets"):
            shutil.rmtree(SKILL_DIR / name, ignore_errors=True)
            shutil.copytree(staging / name, SKILL_DIR / name)
    print(f"Wrote {SKILL_DIR / 'resources'} and {SKILL_DIR / 'assets'}")


if __name__ == "__main__":
    main()

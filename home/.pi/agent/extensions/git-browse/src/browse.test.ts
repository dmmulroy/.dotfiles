import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { after, before } from "node:test";

import { resolveBrowseUrl, type ChooseRemote } from "./browse.ts";
import { deliverUrl } from "./deliver-url.ts";
import type { Run } from "./git.ts";

// Real git against a temp repo, isolated from the user's git config (signing, hooks).
const gitEnv = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };

const run: Run = (command, args, cwd) =>
	new Promise((resolve) => {
		execFile(command, args, { cwd, env: gitEnv }, (error, stdout, stderr) => {
			const code = error ? (typeof error.code === "number" ? error.code : 1) : 0;
			resolve({ stdout, stderr, code });
		});
	});

async function git(cwd: string, ...args: string[]): Promise<string> {
	const result = await run("git", ["-c", "user.name=t", "-c", "user.email=t@example.com", ...args], cwd);
	if (result.code !== 0) throw new Error(`git ${args.join(" ")}: ${result.stderr}`);
	return result.stdout.trim();
}

const neverChoose: ChooseRemote = async () => {
	throw new Error("unexpected remote prompt");
};

let repo: string;
let firstSha: string;

before(async () => {
	repo = await mkdtemp(join(tmpdir(), "git-browse-"));
	await git(repo, "init", "--quiet", "--initial-branch=main");
	await mkdir(join(repo, "src", "lib"), { recursive: true });
	await writeFile(join(repo, "src", "lib", "a.ts"), "export {};\n");
	await writeFile(join(repo, "README.md"), "# t\n");
	await git(repo, "add", ".");
	await git(repo, "commit", "--quiet", "-m", "init");
	firstSha = await git(repo, "rev-parse", "HEAD");

	await git(repo, "remote", "add", "origin", "git@github.com:me/fork.git");
	await git(repo, "remote", "add", "upstream", "https://github.com/them/repo.git");
	// Stand-in for a fetch: origin has main, and origin/HEAD points at it.
	await git(repo, "update-ref", "refs/remotes/origin/main", firstSha);
	await git(repo, "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main");
});

after(async () => {
	await rm(repo, { recursive: true, force: true });
});

async function browse(args: string, cwd = repo) {
	const resolution = await resolveBrowseUrl({ run, cwd, args, chooseRemote: neverChoose });
	assert.ok(resolution);
	return resolution;
}

test("no args opens the current branch on origin", async () => {
	const resolution = await browse("");
	assert.equal(resolution.remote.name, "origin");
	assert.equal(resolution.url, "https://github.com/me/fork/tree/main");
	assert.deepEqual(resolution.notes, []);
});

test("repo, files with lines, directories, and commits", async () => {
	assert.equal((await browse("repo")).url, "https://github.com/me/fork");
	assert.equal((await browse("src/lib/a.ts:2-1")).url, "https://github.com/me/fork/blob/main/src/lib/a.ts#L1-L2");
	assert.equal((await browse("src/lib")).url, "https://github.com/me/fork/tree/main/src/lib");
	assert.equal((await browse(firstSha.slice(0, 8))).url, `https://github.com/me/fork/commit/${firstSha}`);
	assert.equal((await browse("HEAD")).url, `https://github.com/me/fork/commit/${firstSha}`);
});

test("paths are relative to the cwd", async () => {
	assert.equal((await browse("a.ts", join(repo, "src", "lib"))).url, "https://github.com/me/fork/blob/main/src/lib/a.ts");
	assert.equal((await browse(".", join(repo, "src"))).url, "https://github.com/me/fork/tree/main/src");
});

test("an unpushed branch falls back to the repo root or the default branch", async () => {
	await git(repo, "switch", "--quiet", "-c", "local-only");
	try {
		const current = await browse("");
		assert.equal(current.url, "https://github.com/me/fork");
		assert.deepEqual(current.notes, ["branch local-only is not on origin; opened the repo root"]);

		const file = await browse("README.md");
		assert.equal(file.url, "https://github.com/me/fork/blob/main/README.md");
		assert.deepEqual(file.notes, ["branch local-only is not on origin; showing main"]);
	} finally {
		await git(repo, "switch", "--quiet", "main");
	}
});

test("the branch's upstream remote wins over origin", async () => {
	await git(repo, "update-ref", "refs/remotes/upstream/main", firstSha);
	await git(repo, "branch", "--quiet", "--set-upstream-to=upstream/main", "main");
	try {
		const resolution = await browse("");
		assert.equal(resolution.remote.name, "upstream");
		assert.equal(resolution.url, "https://github.com/them/repo/tree/main");
	} finally {
		await git(repo, "branch", "--quiet", "--unset-upstream", "main");
	}
});

test("detached HEAD on a pushed commit opens the tree at that commit", async () => {
	await git(repo, "switch", "--quiet", "--detach", firstSha);
	try {
		assert.equal((await browse("")).url, `https://github.com/me/fork/tree/${firstSha}`);
	} finally {
		await git(repo, "switch", "--quiet", "main");
	}
});

test("errors the user should see", async () => {
	await assert.rejects(browse("--help"), { name: "GitBrowseError", message: "Not a path or commit: --help" });
	await assert.rejects(browse("does-not-exist"), { name: "GitBrowseError", message: "Not a path or commit: does-not-exist" });
	await writeFile(join(repo, "untracked.txt"), "x");
	await assert.rejects(browse("untracked.txt"), { name: "GitBrowseError", message: "untracked.txt is not tracked by git" });
	await assert.rejects(browse("", tmpdir()), { name: "GitBrowseError" });
});

test("several remotes and no origin prompts, and cancelling resolves undefined", async () => {
	const other = await mkdtemp(join(tmpdir(), "git-browse-"));
	try {
		await git(other, "init", "--quiet", "--initial-branch=main");
		await git(other, "remote", "add", "a", "https://github.com/o/a");
		await git(other, "remote", "add", "b", "https://gitlab.com/o/b");
		let offered: string[] = [];
		const resolution = await resolveBrowseUrl({
			run,
			cwd: other,
			args: "repo",
			chooseRemote: async (remotes) => {
				offered = remotes.map((remote) => remote.name);
				return undefined;
			},
		});
		assert.deepEqual(offered, ["a", "b"]);
		assert.equal(resolution, undefined);
	} finally {
		await rm(other, { recursive: true, force: true });
	}
});

test("deliverUrl opens locally and copies over SSH or when the opener fails", async () => {
	const calls: string[] = [];
	const deps = (env: NodeJS.ProcessEnv, code: number) => ({
		run: (async (command, args) => {
			calls.push(`${command} ${args.join(" ")}`);
			return { stdout: "", stderr: "", code };
		}) satisfies Run,
		copyToClipboard: async (text: string) => {
			calls.push(`copy ${text}`);
		},
		env,
		platform: "darwin" as const,
		cwd: repo,
	});

	assert.equal(await deliverUrl("https://x", deps({}, 0)), "opened");
	assert.equal(await deliverUrl("https://x", deps({ SSH_CONNECTION: "1 2 3 4" }, 0)), "copied");
	assert.equal(await deliverUrl("https://x", deps({}, 1)), "copied");
	assert.deepEqual(calls, ["open https://x", "copy https://x", "open https://x", "copy https://x"]);

	const failing = { ...deps({ SSH_CLIENT: "x" }, 0), copyToClipboard: async () => Promise.reject(new Error("no clipboard")) };
	assert.equal(await deliverUrl("https://x", failing), "shown");
});

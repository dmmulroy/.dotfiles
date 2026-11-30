/**
 * Every git (and ssh) process git-browse runs goes through this module.
 * Callers pass `run` so tests can use real git in a temp repo or a fake.
 */

import { realpath, stat } from "node:fs/promises";
import { relative, resolve, sep } from "node:path";

import type { GitRef } from "./browse-url.ts";

export type RunResult = { stdout: string; stderr: string; code: number };
export type Run = (command: string, args: string[], cwd: string) => Promise<RunResult>;

/** A failure the user should see as-is (not a bug). */
export class GitBrowseError extends Error {
	override name = "GitBrowseError";
}

export type GitRemote = { name: string; fetchUrl: string };

export type GitHead =
	| {
			kind: "branch";
			name: string;
			/** Where `git push` would go (branch.pushRemote, remote.pushDefault, upstream). */
			pushRemote: string | null;
			upstreamRemote: string | null;
	  }
	| { kind: "detached"; sha: string };

export type TrackedPath = { kind: "file" | "dir"; repoPath: string };

async function git(run: Run, cwd: string, args: string[]): Promise<RunResult> {
	return run("git", args, cwd);
}

function firstLine(text: string): string {
	return text.split("\n")[0]?.trim() ?? "";
}

export async function getRepoRoot(run: Run, cwd: string): Promise<string> {
	const result = await git(run, cwd, ["rev-parse", "--show-toplevel"]);
	if (result.code !== 0) throw new GitBrowseError(`Not a git repository: ${cwd}`);
	return firstLine(result.stdout);
}

export async function getHead(run: Run, cwd: string): Promise<GitHead> {
	const branch = await git(run, cwd, ["symbolic-ref", "--quiet", "--short", "HEAD"]);
	if (branch.code === 0) {
		const name = firstLine(branch.stdout);
		const remotes = await git(run, cwd, [
			"for-each-ref",
			"--format=%(push:remotename)%00%(upstream:remotename)",
			`refs/heads/${name}`,
		]);
		const [pushRemote = "", upstreamRemote = ""] = firstLine(remotes.stdout).split("\0");
		return {
			kind: "branch",
			name,
			// "." means a local upstream, which has no web page.
			pushRemote: pushRemote && pushRemote !== "." ? pushRemote : null,
			upstreamRemote: upstreamRemote && upstreamRemote !== "." ? upstreamRemote : null,
		};
	}

	const sha = await git(run, cwd, ["rev-parse", "--verify", "--quiet", "HEAD"]);
	if (sha.code !== 0) throw new GitBrowseError("HEAD does not point at a branch or commit");
	return { kind: "detached", sha: firstLine(sha.stdout) };
}

export async function listRemotes(run: Run, cwd: string): Promise<GitRemote[]> {
	const result = await git(run, cwd, ["remote", "-v"]);
	if (result.code !== 0) throw new GitBrowseError(`git remote -v failed: ${result.stderr.trim()}`);

	const remotes: GitRemote[] = [];
	for (const line of result.stdout.split("\n")) {
		const match = /^(\S+)\s+(\S+)\s+\(fetch\)$/.exec(line.trim());
		if (match?.[1] && match[2]) remotes.push({ name: match[1], fetchUrl: match[2] });
	}
	return remotes;
}

/** Whether the remote-tracking refs show `ref` on `remote` (as of the last fetch). */
export async function isRefOnRemote(run: Run, cwd: string, remote: string, ref: GitRef): Promise<boolean> {
	if (ref.kind === "branch") {
		const result = await git(run, cwd, ["rev-parse", "--verify", "--quiet", `refs/remotes/${remote}/${ref.name}`]);
		return result.code === 0;
	}
	const result = await git(run, cwd, [
		"for-each-ref",
		"--count=1",
		"--contains",
		ref.sha,
		"--format=%(refname)",
		`refs/remotes/${remote}/`,
	]);
	return result.code === 0 && result.stdout.trim() !== "";
}

/** The remote's default branch from `refs/remotes/<remote>/HEAD`, if git recorded one. */
export async function getRemoteDefaultBranch(run: Run, cwd: string, remote: string): Promise<string | null> {
	const result = await git(run, cwd, ["symbolic-ref", "--quiet", "--short", `refs/remotes/${remote}/HEAD`]);
	if (result.code !== 0) return null;
	const ref = firstLine(result.stdout);
	return ref.startsWith(`${remote}/`) ? ref.slice(remote.length + 1) : null;
}

/** Full SHA for any revision (sha, HEAD~2, v1.0, main), else null. */
export async function resolveCommit(run: Run, cwd: string, value: string): Promise<string | null> {
	// A leading "-" would be parsed as a git option.
	if (value.startsWith("-")) return null;
	const result = await git(run, cwd, ["rev-parse", "--verify", "--quiet", `${value}^{commit}`]);
	return result.code === 0 ? firstLine(result.stdout) : null;
}

/**
 * Resolves a cwd-relative path to a repo-relative tracked file or directory.
 * Returns null when nothing exists there; throws when it exists but git does not track it.
 */
export async function resolveTrackedPath(run: Run, cwd: string, repoRoot: string, value: string): Promise<TrackedPath | null> {
	const absolute = resolve(cwd, value);
	const stats = await stat(absolute).catch(() => null);
	if (!stats) return null;

	const kind = stats.isDirectory() ? "dir" : "file";
	const tracked = await git(run, cwd, ["ls-files", "--full-name", "--", value]);
	const firstTracked = firstLine(tracked.stdout);
	if (tracked.code !== 0 || firstTracked === "") throw new GitBrowseError(`${value} is not tracked by git`);

	if (kind === "file") return { kind, repoPath: firstTracked };

	const repoPath = relative(await realpath(repoRoot), await realpath(absolute)).split(sep).join("/");
	return { kind, repoPath };
}

/** Tracked files relative to `cwd`, for argument completion. */
export async function listTrackedFiles(run: Run, cwd: string): Promise<string[]> {
	const result = await git(run, cwd, ["ls-files"]);
	if (result.code !== 0) return [];
	return result.stdout.split("\n").filter((line) => line !== "");
}

/** Real host name for an ssh_config alias (`Host github-work` → `github.com`). */
export async function resolveSshHostname(run: Run, cwd: string, alias: string): Promise<string | null> {
	const result = await run("ssh", ["-G", alias], cwd);
	if (result.code !== 0) return null;
	for (const line of result.stdout.split("\n")) {
		const match = /^hostname\s+(\S+)$/i.exec(line.trim());
		if (match?.[1]) return match[1];
	}
	return null;
}

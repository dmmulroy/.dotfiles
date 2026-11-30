/**
 * Resolves `/gitbrowse <args>` to a URL: parse args, read git state, pick a
 * remote, pick a ref the remote actually has, then build the forge URL.
 */

import { parseBrowseArgs, type BrowseRequest } from "./browse-args.ts";
import { buildBrowseUrl, type BrowseTarget, type GitRef } from "./browse-url.ts";
import {
	getHead,
	getRemoteDefaultBranch,
	getRepoRoot,
	GitBrowseError,
	isRefOnRemote,
	listRemotes,
	resolveCommit,
	resolveSshHostname,
	resolveTrackedPath,
	type GitHead,
	type Run,
} from "./git.ts";
import { formatRepoUrl, looksLikeSshAlias, parseRemoteUrl } from "./remote-url.ts";

export type BrowsableRemote = { name: string; repoUrl: string };

/** Asks the user to pick among several remotes; undefined means cancelled. */
export type ChooseRemote = (remotes: BrowsableRemote[]) => Promise<BrowsableRemote | undefined>;

export type BrowseResolution = {
	remote: BrowsableRemote;
	url: string;
	/** Fallbacks taken along the way, shown to the user next to the URL. */
	notes: string[];
};

type ResolveContext = { run: Run; cwd: string; repoRoot: string; head: GitHead; remote: BrowsableRemote; notes: string[] };

function shortSha(sha: string): string {
	return sha.slice(0, 7);
}

function describeRef(ref: GitRef): string {
	return ref.kind === "branch" ? `branch ${ref.name}` : `commit ${shortSha(ref.sha)}`;
}

function headRef(head: GitHead): GitRef {
	return head.kind === "branch" ? { kind: "branch", name: head.name } : { kind: "commit", sha: head.sha };
}

async function toBrowsableRemotes(run: Run, cwd: string): Promise<BrowsableRemote[]> {
	const remotes = await listRemotes(run, cwd);
	if (remotes.length === 0) throw new GitBrowseError("No git remotes found");

	const browsable: BrowsableRemote[] = [];
	for (const remote of remotes) {
		let parsed = parseRemoteUrl(remote.fetchUrl);
		if (!parsed) continue;
		if (looksLikeSshAlias(parsed)) {
			const hostname = await resolveSshHostname(run, cwd, parsed.host);
			if (hostname) parsed = { ...parsed, host: hostname };
		}
		browsable.push({ name: remote.name, repoUrl: formatRepoUrl(parsed) });
	}
	if (browsable.length === 0) {
		throw new GitBrowseError(`No remote has a web URL (${remotes.map((remote) => remote.name).join(", ")})`);
	}
	return browsable;
}

/** Push remote, then upstream remote, then origin, then the only remote; otherwise ask. */
export async function pickRemote(
	head: GitHead,
	remotes: BrowsableRemote[],
	chooseRemote: ChooseRemote,
): Promise<BrowsableRemote | undefined> {
	const preferred = head.kind === "branch" ? [head.pushRemote, head.upstreamRemote, "origin"] : ["origin"];
	for (const name of preferred) {
		const remote = remotes.find((candidate) => candidate.name === name);
		if (remote) return remote;
	}
	if (remotes.length === 1) return remotes[0];
	return chooseRemote(remotes);
}

/** HEAD's ref if the remote has it, else the remote's default branch. */
async function refForPaths(context: ResolveContext): Promise<GitRef> {
	const ref = headRef(context.head);
	if (await isRefOnRemote(context.run, context.cwd, context.remote.name, ref)) return ref;

	const defaultBranch = (await getRemoteDefaultBranch(context.run, context.cwd, context.remote.name)) ?? "HEAD";
	context.notes.push(`${describeRef(ref)} is not on ${context.remote.name}; showing ${defaultBranch}`);
	return { kind: "branch", name: defaultBranch };
}

async function resolveTarget(request: BrowseRequest, context: ResolveContext): Promise<BrowseTarget> {
	const { run, cwd, remote, notes } = context;

	switch (request.kind) {
		case "repo":
			return { kind: "repo" };

		case "current": {
			const ref = headRef(context.head);
			if (await isRefOnRemote(run, cwd, remote.name, ref)) return { kind: "tree", ref };
			notes.push(`${describeRef(ref)} is not on ${remote.name}; opened the repo root`);
			return { kind: "repo" };
		}

		case "path-or-commit": {
			const tracked = await resolveTrackedPath(run, cwd, context.repoRoot, request.value);
			if (tracked) {
				const ref = await refForPaths(context);
				if (tracked.kind === "file") {
					return request.lines
						? { kind: "file", ref, path: tracked.repoPath, lines: request.lines }
						: { kind: "file", ref, path: tracked.repoPath };
				}
				if (request.lines) notes.push("Line ranges only apply to files; ignored");
				return tracked.repoPath === "" ? { kind: "tree", ref } : { kind: "dir", ref, path: tracked.repoPath };
			}

			const sha = await resolveCommit(run, cwd, request.value);
			if (sha) {
				if (!(await isRefOnRemote(run, cwd, remote.name, { kind: "commit", sha }))) {
					notes.push(`commit ${shortSha(sha)} is not on ${remote.name} yet; the page may 404`);
				}
				return { kind: "commit", sha };
			}

			throw new GitBrowseError(`Not a path or commit: ${request.value}`);
		}
	}
}

/** Resolves the URL to open, or undefined when the user cancels the remote picker. */
export async function resolveBrowseUrl(options: {
	run: Run;
	cwd: string;
	args: string;
	chooseRemote: ChooseRemote;
}): Promise<BrowseResolution | undefined> {
	const { run, cwd } = options;
	const request = parseBrowseArgs(options.args);
	const repoRoot = await getRepoRoot(run, cwd);
	const head = await getHead(run, cwd);
	const remote = await pickRemote(head, await toBrowsableRemotes(run, cwd), options.chooseRemote);
	if (!remote) return undefined;

	const notes: string[] = [];
	const target = await resolveTarget(request, { run, cwd, repoRoot, head, remote, notes });
	const { url, exact } = buildBrowseUrl(remote.repoUrl, target);
	if (!exact && target.kind !== "repo") notes.push(`${new URL(url).host} is not a known forge; opened the repo root`);
	return { remote, url, notes };
}

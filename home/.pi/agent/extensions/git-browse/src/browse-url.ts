/**
 * Builds the forge web URL for a browse target. Mirrors Snacks.gitbrowse's
 * `url_patterns`, plus directories and Codeberg/Forgejo.
 */

export type GitRef = { kind: "branch"; name: string } | { kind: "commit"; sha: string };

export type LineRange = { start: number; end: number };

export type BrowseTarget =
	| { kind: "repo" }
	| { kind: "tree"; ref: GitRef }
	| { kind: "commit"; sha: string }
	| { kind: "file"; ref: GitRef; path: string; lines?: LineRange }
	| { kind: "dir"; ref: GitRef; path: string };

export type BrowseUrl = {
	url: string;
	/** False when the host is not a known forge and the URL fell back to the repo root. */
	exact: boolean;
};

type ForgeUrlPatterns = {
	tree(ref: GitRef): string;
	commit(sha: string): string;
	file(ref: GitRef, path: string, lines?: LineRange): string;
	dir(ref: GitRef, path: string): string;
};

type Forge = { name: string; matchesHost(host: string): boolean; patterns: ForgeUrlPatterns };

/** Encodes each path segment but keeps the slashes (branch names like `feat/x`). */
function encodePath(path: string): string {
	return path.split("/").map(encodeURIComponent).join("/");
}

function refName(ref: GitRef): string {
	return encodePath(ref.kind === "branch" ? ref.name : ref.sha);
}

function hashLines(lines: LineRange | undefined, format: (start: number, end: number) => string): string {
	if (!lines) return "";
	return format(lines.start, lines.end);
}

const githubPatterns: ForgeUrlPatterns = {
	tree: (ref) => `/tree/${refName(ref)}`,
	commit: (sha) => `/commit/${sha}`,
	file: (ref, path, lines) =>
		`/blob/${refName(ref)}/${encodePath(path)}` +
		hashLines(lines, (start, end) => (start === end ? `#L${start}` : `#L${start}-L${end}`)),
	dir: (ref, path) => `/tree/${refName(ref)}/${encodePath(path)}`,
};

const gitlabPatterns: ForgeUrlPatterns = {
	tree: (ref) => `/-/tree/${refName(ref)}`,
	commit: (sha) => `/-/commit/${sha}`,
	file: (ref, path, lines) =>
		`/-/blob/${refName(ref)}/${encodePath(path)}` +
		hashLines(lines, (start, end) => (start === end ? `#L${start}` : `#L${start}-${end}`)),
	dir: (ref, path) => `/-/tree/${refName(ref)}/${encodePath(path)}`,
};

const bitbucketPatterns: ForgeUrlPatterns = {
	tree: (ref) => `/src/${refName(ref)}`,
	commit: (sha) => `/commits/${sha}`,
	file: (ref, path, lines) =>
		`/src/${refName(ref)}/${encodePath(path)}` +
		hashLines(lines, (start, end) => (start === end ? `#lines-${start}` : `#lines-${start}:${end}`)),
	dir: (ref, path) => `/src/${refName(ref)}/${encodePath(path)}/`,
};

const sourcehutPatterns: ForgeUrlPatterns = {
	tree: (ref) => `/tree/${refName(ref)}`,
	commit: (sha) => `/commit/${sha}`,
	file: (ref, path, lines) =>
		`/tree/${refName(ref)}/item/${encodePath(path)}` +
		hashLines(lines, (start, end) => (start === end ? `#L${start}` : `#L${start}-${end}`)),
	dir: (ref, path) => `/tree/${refName(ref)}/item/${encodePath(path)}`,
};

/** Gitea and Forgejo put the ref kind in the path: /src/branch/main, /src/commit/<sha>. */
function giteaRef(ref: GitRef): string {
	return ref.kind === "branch" ? `branch/${refName(ref)}` : `commit/${refName(ref)}`;
}

const giteaPatterns: ForgeUrlPatterns = {
	tree: (ref) => `/src/${giteaRef(ref)}`,
	commit: (sha) => `/commit/${sha}`,
	file: (ref, path, lines) =>
		`/src/${giteaRef(ref)}/${encodePath(path)}` +
		hashLines(lines, (start, end) => (start === end ? `#L${start}` : `#L${start}-L${end}`)),
	dir: (ref, path) => `/src/${giteaRef(ref)}/${encodePath(path)}`,
};

/** First match wins. Add a forge by adding an entry here. */
const FORGES: Forge[] = [
	{ name: "GitHub", matchesHost: (host) => host === "github.com" || host.includes("github"), patterns: githubPatterns },
	{ name: "GitLab", matchesHost: (host) => host.includes("gitlab"), patterns: gitlabPatterns },
	{ name: "Bitbucket", matchesHost: (host) => host === "bitbucket.org", patterns: bitbucketPatterns },
	{ name: "SourceHut", matchesHost: (host) => host === "git.sr.ht", patterns: sourcehutPatterns },
	{
		name: "Gitea",
		matchesHost: (host) => host === "codeberg.org" || host.includes("gitea") || host.includes("forgejo"),
		patterns: giteaPatterns,
	},
];

export function buildBrowseUrl(repoUrl: string, target: BrowseTarget): BrowseUrl {
	const repo = repoUrl.replace(/\/+$/, "");
	if (target.kind === "repo") return { url: repo, exact: true };

	const host = new URL(repo).hostname.toLowerCase();
	const forge = FORGES.find((candidate) => candidate.matchesHost(host));
	if (!forge) return { url: repo, exact: false };

	const { patterns } = forge;
	switch (target.kind) {
		case "tree":
			return { url: repo + patterns.tree(target.ref), exact: true };
		case "commit":
			return { url: repo + patterns.commit(target.sha), exact: true };
		case "file":
			return { url: repo + patterns.file(target.ref, target.path, target.lines), exact: true };
		case "dir":
			return { url: repo + patterns.dir(target.ref, target.path), exact: true };
	}
}

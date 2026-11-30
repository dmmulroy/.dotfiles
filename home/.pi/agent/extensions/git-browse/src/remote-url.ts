/**
 * Turns a git remote URL (`git remote -v`) into the forge's web URL for the
 * repository. Mirrors the cases Snacks.gitbrowse's `remote_patterns` handle.
 */

export type ParsedRemoteUrl = {
	/** "https:" or "http:"; SSH and git:// remotes become "https:". */
	protocol: "https:" | "http:";
	/** Host name, plus the port for http(s) remotes that set one. */
	host: string;
	/** Repository path without leading slash or `.git`, e.g. "owner/repo". */
	path: string;
	/** True when the remote is reached over SSH, so `host` may be an ssh_config alias. */
	viaSsh: boolean;
};

const SCHEME_RE = /^[a-z][a-z0-9+.-]*:\/\//i;
// scp-like syntax: [user@]host:path (no scheme, host has no slash)
const SCP_LIKE_RE = /^(?:[^@/\s]+@)?([^:/\s]+):(.+)$/;

function cleanRepoPath(path: string): string {
	return path.replace(/^\/+/, "").replace(/\/+$/, "").replace(/\.git$/, "");
}

export function parseRemoteUrl(remoteUrl: string): ParsedRemoteUrl | null {
	const remote = remoteUrl.trim();

	if (SCHEME_RE.test(remote)) {
		let url: URL;
		try {
			url = new URL(remote);
		} catch {
			return null;
		}
		const scheme = url.protocol;
		if (scheme !== "https:" && scheme !== "http:" && scheme !== "ssh:" && scheme !== "git:" && scheme !== "git+ssh:" && scheme !== "ssh+git:") {
			return null;
		}
		const isHttp = scheme === "https:" || scheme === "http:";
		const path = cleanRepoPath(decodeURIComponent(url.pathname));
		if (!url.hostname || !path) return null;
		return normalizeAzure({
			protocol: scheme === "http:" ? "http:" : "https:",
			host: isHttp ? url.host : url.hostname,
			path,
			viaSsh: !isHttp && scheme !== "git:",
		});
	}

	const scp = SCP_LIKE_RE.exec(remote);
	if (scp) {
		const host = scp[1];
		const path = cleanRepoPath(scp[2] ?? "");
		if (!host || !path) return null;
		return normalizeAzure({ protocol: "https:", host, path, viaSsh: true });
	}

	return null;
}

/** Azure DevOps SSH remotes (`ssh.dev.azure.com:v3/org/project/repo`) live at a different web path. */
function normalizeAzure(remote: ParsedRemoteUrl): ParsedRemoteUrl {
	if (remote.host !== "ssh.dev.azure.com") return remote;
	const match = /^v3\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(remote.path);
	if (!match) return remote;
	return { ...remote, host: "dev.azure.com", path: `${match[1]}/${match[2]}/_git/${match[3]}`, viaSsh: false };
}

export function formatRepoUrl(remote: ParsedRemoteUrl): string {
	return `${remote.protocol}//${remote.host}/${remote.path}`;
}

/** An ssh_config alias such as `github-work` has no dot; real forge hosts do. */
export function looksLikeSshAlias(remote: ParsedRemoteUrl): boolean {
	return remote.viaSsh && !remote.host.includes(".") && remote.host !== "localhost";
}

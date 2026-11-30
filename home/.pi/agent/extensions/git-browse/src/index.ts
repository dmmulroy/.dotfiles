/**
 * /gitbrowse: open the current repo on its forge (GitHub, GitLab, ...) in the
 * browser. The pi version of Snacks.gitbrowse (`<leader>og` in Neovim).
 */

import { copyToClipboard, type ExtensionAPI } from "@earendil-works/pi-coding-agent";

import { resolveBrowseUrl, type BrowsableRemote } from "./browse.ts";
import { deliverUrl } from "./deliver-url.ts";
import { GitBrowseError, listTrackedFiles, type Run } from "./git.ts";
import { completeTrackedPaths } from "./path-completions.ts";

const GIT_TIMEOUT_MS = 5_000;
const COMPLETION_CACHE_MS = 10_000;

export default function gitBrowseExtension(pi: ExtensionAPI) {
	const run: Run = (command, args, cwd) => pi.exec(command, args, { cwd, timeout: GIT_TIMEOUT_MS });

	// Argument completions get no context, so remember the session's cwd.
	let sessionCwd = process.cwd();
	let trackedFilesCache: { cwd: string; at: number; files: string[] } | undefined;

	pi.on("session_start", (_event, ctx) => {
		sessionCwd = ctx.cwd;
		trackedFilesCache = undefined;
	});

	async function trackedFiles(): Promise<string[]> {
		const now = Date.now();
		if (trackedFilesCache?.cwd === sessionCwd && now - trackedFilesCache.at < COMPLETION_CACHE_MS) {
			return trackedFilesCache.files;
		}
		const files = await listTrackedFiles(run, sessionCwd);
		trackedFilesCache = { cwd: sessionCwd, at: now, files };
		return files;
	}

	pi.registerCommand("gitbrowse", {
		description: "Open the repo on GitHub/GitLab/... (args: repo | <path>[:line[-line]] | <revision>)",
		getArgumentCompletions: async (prefix) => {
			if (/\s/.test(prefix)) return null;
			const items = completeTrackedPaths(await trackedFiles(), prefix);
			if ("repo".startsWith(prefix)) items.unshift({ value: "repo", label: "repo", description: "repository home page" });
			return items.length > 0 ? items : null;
		},
		handler: async (args, ctx) => {
			const chooseRemote = async (remotes: BrowsableRemote[]) => {
				const labels = remotes.map((remote) => `${remote.name}  ${remote.repoUrl}`);
				const choice = await ctx.ui.select("Browse which remote?", labels);
				return choice === undefined ? undefined : remotes[labels.indexOf(choice)];
			};

			try {
				const resolution = await resolveBrowseUrl({ run, cwd: ctx.cwd, args, chooseRemote });
				if (!resolution) return;

				const outcome = await deliverUrl(resolution.url, {
					run,
					copyToClipboard,
					env: process.env,
					platform: process.platform,
					cwd: ctx.cwd,
				});
				const verb = { opened: "Opened", copied: "Copied", shown: "Open" }[outcome];
				const lines = [`${verb} [${resolution.remote.name}] ${resolution.url}`, ...resolution.notes];
				ctx.ui.notify(lines.join("\n"), resolution.notes.length > 0 ? "warning" : "info");
			} catch (error) {
				if (error instanceof GitBrowseError) {
					ctx.ui.notify(`gitbrowse: ${error.message}`, "error");
					return;
				}
				throw error;
			}
		},
	});
}

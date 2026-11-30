/**
 * Gets a URL to the user's browser: open it locally, or copy it when pi runs
 * over SSH (pi's copyToClipboard sends OSC 52 to the client terminal).
 */

import type { Run } from "./git.ts";

/** "shown" means neither worked; the caller still shows the URL. */
export type DeliveryOutcome = "opened" | "copied" | "shown";

export type DeliverUrlDependencies = {
	run: Run;
	copyToClipboard: (text: string) => Promise<void>;
	env: NodeJS.ProcessEnv;
	platform: NodeJS.Platform;
	cwd: string;
};

/** Same markers pi's clipboard uses to decide a session is remote. */
export function isRemoteSession(env: NodeJS.ProcessEnv): boolean {
	return Boolean(env.SSH_CONNECTION || env.SSH_CLIENT || env.MOSH_CONNECTION);
}

function browserOpener(platform: NodeJS.Platform): string | null {
	if (platform === "darwin") return "open";
	if (platform === "linux" || platform === "freebsd" || platform === "openbsd") return "xdg-open";
	return null;
}

export async function deliverUrl(url: string, deps: DeliverUrlDependencies): Promise<DeliveryOutcome> {
	const opener = browserOpener(deps.platform);
	if (opener && !isRemoteSession(deps.env)) {
		const result = await deps.run(opener, [url], deps.cwd).catch(() => null);
		if (result?.code === 0) return "opened";
	}
	try {
		await deps.copyToClipboard(url);
		return "copied";
	} catch {
		return "shown";
	}
}

import type { LineRange } from "./browse-url.ts";

/** What the user typed after `/gitbrowse`, before consulting git. */
export type BrowseRequest =
	| { kind: "current" }
	| { kind: "repo" }
	/** A path (file or directory) or a commit; git decides which. */
	| { kind: "path-or-commit"; value: string; lines?: LineRange };

const LINE_SUFFIX_RE = /^(.+?):(\d+)(?:-(\d+))?$/;

export function parseBrowseArgs(args: string): BrowseRequest {
	const value = args.trim();
	if (value === "") return { kind: "current" };
	if (value === "repo") return { kind: "repo" };

	const match = LINE_SUFFIX_RE.exec(value);
	if (!match) return { kind: "path-or-commit", value };

	const start = Number(match[2]);
	const end = match[3] === undefined ? start : Number(match[3]);
	return {
		kind: "path-or-commit",
		value: match[1] ?? value,
		lines: { start: Math.min(start, end), end: Math.max(start, end) },
	};
}

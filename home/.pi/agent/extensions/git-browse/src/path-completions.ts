import type { AutocompleteItem } from "@earendil-works/pi-tui";

const MAX_COMPLETIONS = 50;

/**
 * Completes one path segment at a time from `git ls-files` output: typing
 * `src/co` offers `src/components/` and `src/config.ts`, not every file below.
 */
export function completeTrackedPaths(trackedFiles: readonly string[], prefix: string): AutocompleteItem[] {
	const slash = prefix.lastIndexOf("/");
	const directory = prefix.slice(0, slash + 1);

	const directories = new Set<string>();
	const files = new Set<string>();
	for (const file of trackedFiles) {
		if (!file.startsWith(prefix)) continue;
		const rest = file.slice(directory.length);
		const nextSlash = rest.indexOf("/");
		if (nextSlash === -1) files.add(file);
		else directories.add(directory + rest.slice(0, nextSlash + 1));
	}

	return [...[...directories].sort(), ...[...files].sort()]
		.slice(0, MAX_COMPLETIONS)
		.map((value) => ({ value, label: value }));
}

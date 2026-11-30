import assert from "node:assert/strict";
import test from "node:test";

import { formatRepoUrl, looksLikeSshAlias, parseRemoteUrl } from "./remote-url.ts";

function repoUrl(remote: string): string | null {
	const parsed = parseRemoteUrl(remote);
	return parsed ? formatRepoUrl(parsed) : null;
}

test("remote URLs become web URLs (Snacks.gitbrowse remote_patterns cases)", () => {
	const cases: Array<[string, string | null]> = [
		["https://github.com/owner/repo.git", "https://github.com/owner/repo"],
		["https://github.com/owner/repo", "https://github.com/owner/repo"],
		["https://github.com/owner/repo/", "https://github.com/owner/repo"],
		["https://token@github.com/owner/repo.git", "https://github.com/owner/repo"],
		["https://user:pass@gitlab.example.com:8443/group/sub/repo.git", "https://gitlab.example.com:8443/group/sub/repo"],
		["http://git.internal/owner/repo.git", "http://git.internal/owner/repo"],
		["git@github.com:owner/repo.git", "https://github.com/owner/repo"],
		["git@github.com:owner/repo", "https://github.com/owner/repo"],
		["org-123@github.com:owner/repo.git", "https://github.com/owner/repo"],
		["github.com:owner/repo.git", "https://github.com/owner/repo"],
		["ssh://git@github.com/owner/repo.git", "https://github.com/owner/repo"],
		["ssh://git@gitlab.com:2222/group/repo.git", "https://gitlab.com/group/repo"],
		["git+ssh://git@github.com/owner/repo.git", "https://github.com/owner/repo"],
		["git://git.sr.ht/~user/repo", "https://git.sr.ht/~user/repo"],
		["git@ssh.dev.azure.com:v3/org/project/repo", "https://dev.azure.com/org/project/_git/repo"],
		["https://org@dev.azure.com/org/project/_git/repo", "https://dev.azure.com/org/project/_git/repo"],
		["/srv/git/repo.git", null],
		["../sibling", null],
		["file:///srv/git/repo.git", null],
		["https://github.com/", null],
	];
	for (const [remote, expected] of cases) {
		assert.equal(repoUrl(remote), expected, remote);
	}
});

test("only dotless SSH hosts look like ssh_config aliases", () => {
	assert.equal(looksLikeSshAlias(parseRemoteUrl("github-work:owner/repo")!), true);
	assert.equal(looksLikeSshAlias(parseRemoteUrl("git@github.com:owner/repo")!), false);
	assert.equal(looksLikeSshAlias(parseRemoteUrl("https://intranet/owner/repo")!), false);
	assert.equal(looksLikeSshAlias(parseRemoteUrl("localhost:owner/repo")!), false);
});

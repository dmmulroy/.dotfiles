import assert from "node:assert/strict";
import test from "node:test";

import { buildBrowseUrl, type BrowseTarget, type GitRef } from "./browse-url.ts";

const branch: GitRef = { kind: "branch", name: "feat/x" };
const commit: GitRef = { kind: "commit", sha: "abc1234def" };

function url(repo: string, target: BrowseTarget): string {
	return buildBrowseUrl(repo, target).url;
}

test("GitHub URLs", () => {
	const repo = "https://github.com/o/r";
	assert.equal(url(repo, { kind: "repo" }), repo);
	assert.equal(url(repo, { kind: "tree", ref: branch }), `${repo}/tree/feat/x`);
	assert.equal(url(repo, { kind: "commit", sha: "abc1234def" }), `${repo}/commit/abc1234def`);
	assert.equal(url(repo, { kind: "file", ref: branch, path: "src/a.ts" }), `${repo}/blob/feat/x/src/a.ts`);
	assert.equal(
		url(repo, { kind: "file", ref: commit, path: "src/a.ts", lines: { start: 3, end: 9 } }),
		`${repo}/blob/abc1234def/src/a.ts#L3-L9`,
	);
	assert.equal(url(repo, { kind: "file", ref: branch, path: "a.ts", lines: { start: 4, end: 4 } }), `${repo}/blob/feat/x/a.ts#L4`);
	assert.equal(url(repo, { kind: "dir", ref: branch, path: "src/lib" }), `${repo}/tree/feat/x/src/lib`);
});

test("GitLab, Bitbucket, SourceHut, and Codeberg URLs", () => {
	const lines = { start: 1, end: 5 };
	assert.equal(
		url("https://gitlab.com/g/r", { kind: "file", ref: branch, path: "a.ts", lines }),
		"https://gitlab.com/g/r/-/blob/feat/x/a.ts#L1-5",
	);
	assert.equal(url("https://gitlab.example.com/g/r", { kind: "tree", ref: branch }), "https://gitlab.example.com/g/r/-/tree/feat/x");
	assert.equal(
		url("https://bitbucket.org/o/r", { kind: "file", ref: branch, path: "a.ts", lines }),
		"https://bitbucket.org/o/r/src/feat/x/a.ts#lines-1:5",
	);
	assert.equal(url("https://bitbucket.org/o/r", { kind: "commit", sha: "abc" }), "https://bitbucket.org/o/r/commits/abc");
	assert.equal(
		url("https://git.sr.ht/~u/r", { kind: "dir", ref: branch, path: "src" }),
		"https://git.sr.ht/~u/r/tree/feat/x/item/src",
	);
	assert.equal(url("https://codeberg.org/o/r", { kind: "tree", ref: branch }), "https://codeberg.org/o/r/src/branch/feat/x");
	assert.equal(
		url("https://codeberg.org/o/r", { kind: "file", ref: commit, path: "a.ts", lines }),
		"https://codeberg.org/o/r/src/commit/abc1234def/a.ts#L1-L5",
	);
});

test("path segments are encoded, slashes kept", () => {
	assert.equal(
		url("https://github.com/o/r", { kind: "file", ref: { kind: "branch", name: "fix#1" }, path: "docs/a b.md" }),
		"https://github.com/o/r/blob/fix%231/docs/a%20b.md",
	);
});

test("unknown hosts fall back to the repo root", () => {
	assert.deepEqual(buildBrowseUrl("https://git.example.com/o/r/", { kind: "tree", ref: branch }), {
		url: "https://git.example.com/o/r",
		exact: false,
	});
	assert.deepEqual(buildBrowseUrl("https://git.example.com/o/r", { kind: "repo" }), {
		url: "https://git.example.com/o/r",
		exact: true,
	});
});

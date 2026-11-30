import assert from "node:assert/strict";
import test from "node:test";

import { parseBrowseArgs } from "./browse-args.ts";
import { completeTrackedPaths } from "./path-completions.ts";

test("parseBrowseArgs", () => {
	assert.deepEqual(parseBrowseArgs(""), { kind: "current" });
	assert.deepEqual(parseBrowseArgs("   "), { kind: "current" });
	assert.deepEqual(parseBrowseArgs("repo"), { kind: "repo" });
	assert.deepEqual(parseBrowseArgs("src/a.ts"), { kind: "path-or-commit", value: "src/a.ts" });
	assert.deepEqual(parseBrowseArgs("abc1234"), { kind: "path-or-commit", value: "abc1234" });
	assert.deepEqual(parseBrowseArgs("src/a.ts:12"), {
		kind: "path-or-commit",
		value: "src/a.ts",
		lines: { start: 12, end: 12 },
	});
	assert.deepEqual(parseBrowseArgs(" src/a.ts:20-10 "), {
		kind: "path-or-commit",
		value: "src/a.ts",
		lines: { start: 10, end: 20 },
	});
});

test("completeTrackedPaths offers one segment at a time", () => {
	const files = ["README.md", "src/a.ts", "src/lib/b.ts", "src/lib/c.ts", "scripts/x.sh"];
	const values = (prefix: string) => completeTrackedPaths(files, prefix).map((item) => item.value);

	assert.deepEqual(values(""), ["scripts/", "src/", "README.md"]);
	assert.deepEqual(values("s"), ["scripts/", "src/"]);
	assert.deepEqual(values("src/"), ["src/lib/", "src/a.ts"]);
	assert.deepEqual(values("src/lib/c"), ["src/lib/c.ts"]);
	assert.deepEqual(values("nope"), []);
});

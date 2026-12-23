#!/usr/bin/env node

// The place of each error that a RailsHx macro reports (haxe_ruby-5ef1.27).
//
// Usage: node scripts/ci/rails-macro-positions-smoke.js <group>...
// A group is a key of test/fixtures/rails_macro_positions/cases.json. The npm
// script that owns a macro runs its group: `mailer` in test:action-mailer,
// `view` and `params` in test:action-controller-params, `job` in
// test:active-job, and `connection` in test:action-cable. To cover a new
// message, add a case to the table.

const { readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { positionCases } = require("./lib/position-cases");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_macro_positions");
const groups = JSON.parse(readFileSync(join(fixtureRoot, "cases.json"), "utf8"));
const names = process.argv.slice(2);
if (names.length === 0 || names.some((name) => !Object.hasOwn(groups, name))) {
  console.error(`[rails-macro-positions] Name one or more of: ${Object.keys(groups).join(", ")}`);
  process.exit(1);
}

const workRoot = join(root, "test", ".generated", `rails_macro_positions_${names.join("_")}`);
rmSync(workRoot, { force: true, recursive: true });
const cases = positionCases({ sourceDir: join(fixtureRoot, "src_haxe"), workRoot });
cases.compileValid();
let count = 0;
for (const testCase of names.flatMap((name) => groups[name])) {
  cases.expect(testCase, { fails: true });
  count += 1;
}
if (cases.failures.length > 0) {
  console.error(`[rails-macro-positions] ${cases.failures.join("\n  ")}`);
  process.exit(1);
}
console.log(`[rails-macro-positions] OK (${names.join(", ")}: ${count} errors)`);

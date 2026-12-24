#!/usr/bin/env node

// Typed ActiveRecord queries over more than one model, aggregates, group keys,
// subqueries, and optimistic locking (haxe_ruby-5ef1.42).
//
// The snapshot case `rails_typed_queries` owns the generated Ruby. This smoke
// owns what a snapshot cannot show:
//   1. Each mistake in test/fixtures/rails_typed_queries/cases.json is a compile
//      error at the given place (lib/position-cases.js): a wrong column, a
//      wrong type, a missing join (RHX2049), a wrong group key.
//   2. The generated queries give the right rows and Ruby types on ActiveRecord
//      with SQLite (`runtime.rb`). It also shows that a value never becomes SQL
//      text, and that Rails fails on what the compiler rejects. Without the
//      gems the run is skipped; REQUIRE_RAILS=1 makes it mandatory.
//
// TYPED_QUERIES_DATABASE_URL runs the same checks on another database. The
// script drops and creates the tables customers, reps, and invoices in it.

const { readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { runWithActiveRecord } = require("./lib/active-record-sqlite");
const { positionCases } = require("./lib/position-cases");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_typed_queries");
const workRoot = join(root, "test", ".generated", "rails_typed_queries");
// The number of `check` and `raises` calls in runtime.rb.
const expectedRuntimeChecks = 38;

rmSync(workRoot, { force: true, recursive: true });

const { errors } = JSON.parse(readFileSync(join(fixtureRoot, "cases.json"), "utf8"));
const cases = positionCases({ sourceDir: join(fixtureRoot, "src_haxe"), workRoot });
const out = cases.compileValid();
for (const testCase of errors) cases.expect(testCase, { fails: true });
if (cases.failures.length > 0) fail(cases.failures.join("\n  "));

const checks = runWithActiveRecord({
  workRoot,
  args: [join(fixtureRoot, "runtime.rb"), out],
  expectedChecks: expectedRuntimeChecks,
  fail,
});
const runtime = checks === null ? "runtime skipped: ActiveRecord/SQLite is unavailable, set REQUIRE_RAILS=1 to require it" : `${checks} runtime checks`;
console.log(`[rails-typed-queries] OK (${errors.length} errors, ${runtime})`);

function fail(message) {
  console.error(`[rails-typed-queries] ${message}`);
  process.exit(1);
}

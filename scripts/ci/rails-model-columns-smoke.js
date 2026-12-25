#!/usr/bin/env node

// The columns of a RailsHx model, from the declaration to a request.
//
//   1. A JSON column in a permit list takes any JSON, and no other key. The
//      generated controller and models run on Rails with hostile requests
//      (`runtime.rb`). Without the gems the run is skipped; REQUIRE_RAILS=1
//      makes it mandatory.
//   2. A column without `dbType` has the type of the value of its Haxe type.
//      `runtime.rb` runs the generated migration, and saves and reads a record.
//   3. RHX2050 (a table name that differs from the one of Rails), RHX2051
//      (a column of the Haxe type Date) and RHX2052 (a singular route name that
//      differs from the one of Rails) are warnings, and errors under their
//      strict defines.

const { readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { runWithActiveRecord } = require("./lib/active-record-sqlite");
const { positionCases } = require("./lib/position-cases");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_model_columns");
const workRoot = join(root, "test", ".generated", "rails_model_columns");

rmSync(workRoot, { force: true, recursive: true });

const { tableName, dateColumn, resourceName } = JSON.parse(readFileSync(join(fixtureRoot, "cases.json"), "utf8"));
const cases = positionCases({ sourceDir: join(fixtureRoot, "src_haxe"), workRoot });
const out = cases.compileValid();
for (const [list, code, define] of [
  [tableName, "RHX2050", "reflaxe_ruby_strict_model_table_names"],
  [dateColumn, "RHX2051", "reflaxe_ruby_strict_date_columns"],
  [resourceName, "RHX2052", "reflaxe_ruby_strict_resource_names"],
]) {
  for (const testCase of list) {
    cases.expect(testCase, { fails: false, tag: `Warning : [${code}] ` });
    cases.expect(testCase, { fails: true, tag: `[${code}] `, defines: [define] });
  }
}
if (cases.failures.length > 0) fail(cases.failures.join("\n  "));

const controller = readFileSync(join(out, "app", "controllers", "boards_controller.rb"), "utf8");
for (const line of [
  'self.params().require("board").then { |attributes| attributes.except(:prefs, :steps).permit([:title, :card_ids, {card_ids: []}]).merge(attributes.slice(:prefs, :steps).to_unsafe_h()) }',
  'self.params().require("board").permit([:title])',
]) {
  if (!controller.includes(line)) fail(`the controller must contain ${line}:\n${controller}`);
}

const checks = runWithActiveRecord({ workRoot, args: [join(fixtureRoot, "runtime.rb"), out], expectedChecks: 23, fail, rails: true });
console.log(`[rails-model-columns] OK (${checks === null ? "runtime skipped: set REQUIRE_RAILS=1 to require it" : `${checks} runtime checks`})`);

function fail(message) {
  console.error(`[rails-model-columns] ${message}`);
  process.exit(1);
}

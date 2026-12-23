#!/usr/bin/env node

// Association options of a RailsHx model: `counterCache`, `touch`,
// `primaryKey`, `polymorphic` and `as`, and the checks that need a second
// model (haxe_ruby-5ef1.27).
//
// The snapshot case `rails_association_options` owns the generated models and
// migration. This smoke owns what a snapshot cannot show:
//   1. Each mistake in test/fixtures/rails_association_options/cases.json is a
//      compile error at the given place (lib/position-cases.js).
//   2. A mistake that Rails does not report is warning RHX2045, and an error
//      under -D reflaxe_ruby_strict_associations.
//   3. The generated models work on ActiveRecord with SQLite (`runtime.rb`),
//      which also shows that Rails fails on what the compiler rejects, and
//      compares RailsInflections with Active Support. Without the gems the run
//      is skipped; REQUIRE_RAILS=1 makes it mandatory.

const { existsSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { positionCases, reflaxeSrc } = require("./lib/position-cases");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_association_options");
const sourceDir = join(fixtureRoot, "src_haxe");
const workRoot = join(root, "test", ".generated", "rails_association_options");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const strictDefine = "reflaxe_ruby_strict_associations";
// The number of `check` and `raises` calls in runtime.rb.
const expectedRuntimeChecks = 20;
const inflectionWords = [
  "todo", "user", "status", "address", "person", "people", "child", "children", "woman", "women", "news", "series", "fish",
  "quiz", "quizzes", "box", "boxes", "bus", "buses", "alias", "octopus", "octopi", "ox", "oxen", "axis", "axes", "analysis",
  "analyses", "diagnosis", "thesis", "bases", "medium", "media", "datum", "data", "matrix", "matrices", "index", "indices",
  "wife", "wives", "leaf", "leaves", "hive", "hives", "archive", "move", "moves", "shoe", "shoes", "hero", "heroes", "tomato",
  "category", "categories", "query", "day", "days", "mouse", "mice", "database", "databases", "process", "processes", "movie",
  "movies", "information", "line_item", "line_items", "todo_owners", "sales_people", "staff", "reply", "replies", "half",
];

rmSync(workRoot, { force: true, recursive: true });

const { errors, warnings } = JSON.parse(readFileSync(join(fixtureRoot, "cases.json"), "utf8"));
const cases = positionCases({ sourceDir, workRoot });
const out = cases.compileValid();
for (const testCase of errors) cases.expect(testCase, { fails: true });
for (const testCase of warnings) {
  cases.expect(testCase, { fails: false, tag: "Warning : [RHX2045] " });
  cases.expect(testCase, { fails: true, tag: "[RHX2045] ", defines: [strictDefine] });
}
if (cases.failures.length > 0) fail(cases.failures.join("\n  "));

const runtime = runGeneratedModels();
console.log(`[rails-association-options] OK (${errors.length} errors, ${warnings.length} warnings, ${runtime})`);

function runGeneratedModels() {
  const probe = run("haxe", [
    "-D", "reflaxe_runtime", "-cp", join(root, "src"), "-cp", fixtureRoot, "-cp", reflaxeSrc,
    "--run", "InflectionsProbe", ...inflectionWords,
  ]);
  if (probe.status !== 0) {
    process.stderr.write(probe.output);
    fail("The inflection probe failed.");
  }
  const inflections = join(workRoot, "inflections.json");
  writeFileSync(inflections, probe.stdout);
  const args = [join(fixtureRoot, "runtime.rb"), out, inflections];

  let result;
  if (run("ruby", ["-e", 'require "active_record"; require "sqlite3"']).status === 0) {
    result = run("ruby", args);
  } else if (!requireRails) {
    return "runtime skipped: ActiveRecord/SQLite is unavailable, set REQUIRE_RAILS=1 to require it";
  } else {
    const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
    const gemfile = join(workRoot, "Gemfile");
    writeFileSync(gemfile, [
      'source "https://rubygems.org"',
      `gem "activerecord", "${supportMatrix.railsHx.verifiedRuntime.railsVersion}"`,
      'gem "sqlite3", "~> 2.10", ">= 2.10.2"',
      "",
    ].join("\n"));
    const env = { ...process.env, BUNDLE_GEMFILE: gemfile };
    if (run("bundle", ["check"], env).status !== 0) {
      const install = run("bundle", ["install"], env);
      if (install.status !== 0) {
        process.stderr.write(install.output);
        fail("Unable to install the verified ActiveRecord/SQLite bundle.");
      }
    }
    result = run("bundle", ["exec", "ruby", ...args], env);
  }
  const checks = result.stdout.split("\n").filter((line) => line.startsWith("ok ")).length;
  if (result.status !== 0 || checks !== expectedRuntimeChecks) {
    process.stderr.write(result.output);
    fail(`The generated models failed or ran ${checks} of ${expectedRuntimeChecks} checks.`);
  }
  return `${checks} runtime checks`;
}

function run(command, args, env = process.env) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8", env });
  if (result.error) fail(`${command} failed to start: ${result.error.message}`);
  return { status: result.status, stdout: result.stdout, output: `${result.stdout}\n${result.stderr}` };
}

function fail(message) {
  console.error(`[rails-association-options] ${message}`);
  process.exit(1);
}

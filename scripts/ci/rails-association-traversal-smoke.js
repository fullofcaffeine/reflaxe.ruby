#!/usr/bin/env node

// Typed association traversal smoke (`post.author.name`, `author.posts.where`).
//
// The snapshot case `rails_association_traversal` owns the generated
// controller, ERB and model shape. This smoke owns what a snapshot cannot
// show: each mistake below is a Haxe compile error at the user's source, and
// a failed compile writes no Rails output.
//   1. A misspelled field on the target of a `belongs_to`.
//   2. An unknown column in a `where` on a `has_many` reader.
//   3. A field read on the `has_many` relation itself.
//   4. Under `@:nullSafety(Strict)`, a read through an `optional: true`
//      `belongs_to` or a `has_one` without a null check.
//   5. `@:rubyEnumerable` with an argument.
//
// It also runs the generated relation loops of `reports.PostDigest` against
// ActiveRecord and SQLite (`runtime.rb`): a Haxe `for` over a relation emits
// `relation.each do |post|`, and only a database shows that the loop visits
// the right rows with one query. Without Rails the run is skipped;
// REQUIRE_RAILS=1 makes it mandatory.

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_association_traversal");
const sourceDir = join(fixtureRoot, "src_haxe");
const workRoot = join(root, "test", ".generated", "rails_association_traversal");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";

// The number of `check` calls in runtime.rb.
const expectedRuntimeChecks = 14;

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source.");
}
rmSync(workRoot, { force: true, recursive: true });

const valid = compile(join(workRoot, "out"), []);
if (valid.status !== 0) {
  process.stdout.write(valid.stdout);
  process.stderr.write(valid.stderr);
  fail("The valid association traversal fixture did not compile.");
}

// Each invalid directory replaces one module of the fixture.
const controller = join("controllers", "AuthorReportsController.hx");
const invalidCases = [
  { name: "missing_target_field", diagnostic: "models.Author has no field nmae", location: join("views", "AuthorReportView.hx") + ":39:" },
  { name: "unknown_collection_column", diagnostic: "has extra field isPublishd", location: controller + ":14:" },
  { name: "collection_field_read", diagnostic: "has no field title", location: controller + ":14:" },
  {
    name: "optional_belongs_to_without_check",
    diagnostic: 'Null safety: Cannot access "name" of a nullable value.',
    location: controller + ":15:",
  },
  { name: "has_one_without_check", diagnostic: 'Null safety: Cannot access "bio" of a nullable value.', location: controller + ":15:" },
  {
    name: "enumerable_marker_with_argument",
    diagnostic: "@:rubyEnumerable marks an extern class whose Ruby value has `each`, and takes no arguments.",
    location: controller + ":6:",
  },
];
for (const testCase of invalidCases) {
  const invalidOut = join(workRoot, `invalid_${testCase.name}`);
  const result = compile(invalidOut, [join(fixtureRoot, "invalid", testCase.name)]);
  const output = `${result.stdout}\n${result.stderr}`;
  if (result.status === 0) {
    fail(`Invalid association traversal fixture ${testCase.name} compiled successfully.`);
  }
  if (output.includes("Uncaught exception")) {
    process.stderr.write(output);
    fail(`${testCase.name} reported an uncaught macro exception instead of a positioned diagnostic.`);
  }
  const line = output.split("\n").find((candidate) => candidate.includes(testCase.diagnostic));
  if (line == null) {
    process.stderr.write(output);
    fail(`${testCase.name} failed without the expected diagnostic: ${testCase.diagnostic}`);
  }
  if (!line.includes(join("invalid", testCase.name, testCase.location))) {
    process.stderr.write(output);
    fail(`${testCase.name} diagnostic is not positioned at ${testCase.location}`);
  }
  if (existsSync(join(invalidOut, "app"))) {
    fail(`${testCase.name} wrote output although the compile failed.`);
  }
}

const runtimeChecks = runRelationLoops(join(workRoot, "out"));
console.log(`[rails-association-traversal] OK (${invalidCases.length} negative fixtures, ${runtimeChecks})`);

// Runs `runtime.rb` with the installed ActiveRecord, or with the verified
// bundle when REQUIRE_RAILS=1 and the gems are not installed.
function runRelationLoops(outputDir) {
  const runtimeArgs = [join(fixtureRoot, "runtime.rb"), outputDir];
  const options = { cwd: root, encoding: "utf8" };
  const probe = spawnSync("ruby", ["-e", 'require "active_record"; require "sqlite3"'], options);
  let result;
  if (probe.status === 0) {
    result = spawnSync("ruby", runtimeArgs, options);
  } else if (!requireRails) {
    return "relation loop runtime skipped: ActiveRecord/SQLite is unavailable, set REQUIRE_RAILS=1 to require it";
  } else {
    const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
    const gemfile = join(workRoot, "Gemfile");
    mkdirSync(workRoot, { recursive: true });
    writeFileSync(gemfile, [
      'source "https://rubygems.org"',
      "",
      `gem "activerecord", "${supportMatrix.railsHx.verifiedRuntime.railsVersion}"`,
      'gem "sqlite3", "~> 2.10", ">= 2.10.2"',
      "",
    ].join("\n"));
    const env = { ...process.env, BUNDLE_GEMFILE: gemfile };
    if (spawnSync("bundle", ["check"], { ...options, env }).status !== 0) {
      const install = spawnSync("bundle", ["install"], { ...options, env });
      if (install.status !== 0) {
        process.stderr.write(`${install.stdout}\n${install.stderr}`);
        fail("Unable to install the verified ActiveRecord/SQLite bundle.");
      }
    }
    result = spawnSync("bundle", ["exec", "ruby", ...runtimeArgs], { ...options, env });
  }
  const checks = (result.stdout ?? "").split("\n").filter((line) => line.startsWith("ok "));
  if (result.status !== 0 || checks.length !== expectedRuntimeChecks) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    fail(`The relation loop runtime failed or ran ${checks.length} of ${expectedRuntimeChecks} checks.`);
  }
  return `${checks.length} relation loop runtime checks`;
}

// Later class paths win in Haxe, so an override directory replaces the
// matching module of the base fixture.
function compile(outputDir, overrideDirs) {
  const result = spawnSync("haxe", [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_strict_examples",
    "-D",
    "reflaxe_ruby_rails",
    "-cp",
    join(root, "src"),
    "-cp",
    sourceDir,
    ...overrideDirs.flatMap((dir) => ["-cp", dir]),
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ], { cwd: root, encoding: "utf8" });
  if (result.error) {
    fail(`haxe failed to start: ${result.error.message}`);
  }
  return result;
}

function fail(message) {
  console.error(`[rails-association-traversal] ${message}`);
  process.exit(1);
}

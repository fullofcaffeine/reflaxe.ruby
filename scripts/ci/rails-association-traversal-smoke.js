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

const { existsSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_association_traversal");
const sourceDir = join(fixtureRoot, "src_haxe");
const workRoot = join(root, "test", ".generated", "rails_association_traversal");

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

console.log(`[rails-association-traversal] OK (${invalidCases.length} negative fixtures)`);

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

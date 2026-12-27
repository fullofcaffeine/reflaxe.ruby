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
//   6. A wrong value in nested association criteria (`where({items: {...}})`)
//      when the associated model is still being built, so its column types
//      come from its source file (`nested_criteria/`). Earlier releases
//      widened such a column to `Dynamic`. A type that the source file does
//      not name is warning RHX2016, and an error under
//      -D reflaxe_ruby_strict_model_column_types.
//   7. A wrong value for a `@:railsColumn` declared without a type: a literal
//      initializer gives its type, any other initializer is RHX2016.
//   8. A wrong value for a private enum abstract column of the associated
//      model (`family.Child`), read from source and from the built class.
//      Haxe gives a private type no path outside its module, and earlier
//      releases failed both models with "Type not found : Grade".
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

const nestedCases = checkNestedCriteriaColumnTypes();

const runtimeChecks = runRelationLoops(join(workRoot, "out"));
console.log(`[rails-association-traversal] OK (${invalidCases.length} negative fixtures, ${nestedCases} nested criteria cases, ${runtimeChecks})`);

// `nested_criteria/src_haxe/Main.hx` imports `catalog.Item` first, so
// `accounts.Owner` reads the columns of `Item` from `catalog/Item.hx`.
function checkNestedCriteriaColumnTypes() {
  const nestedRoot = join(fixtureRoot, "nested_criteria");
  const nestedSource = join(nestedRoot, "src_haxe");
  const valid = compile(join(workRoot, "nested_valid"), [], nestedSource);
  const validOutput = `${valid.stdout}\n${valid.stderr}`;
  if (valid.status !== 0 || validOutput.includes("RHX2016")) {
    process.stderr.write(validOutput);
    fail("The nested criteria fixture should compile without RHX2016: every column type is resolvable from its source.");
  }
  const queries = readFileSync(join(workRoot, "nested_valid", "app", "lib", "railshx", "generated", "reports", "owner_queries.rb"), "utf8");
  if (!queries.includes('Owner.joins(:items).where(items: {kind: "box", label: {text: "fragile"}}).count()') || !queries.includes('Owner.where(tier: "gold").count()')) {
    process.stderr.write(queries);
    fail("The nested criteria fixture should emit an ordinary nested ActiveRecord where.");
  }

  const child = readFileSync(join(workRoot, "nested_valid", "app", "models", "child.rb"), "utf8");
  if (!child.includes('Parent.joins(:children).where(children: {grade: "top"}).count()') || !child.includes('Household.joins(:children).where(children: {grade: "top"}).count()')) {
    process.stderr.write(child);
    fail("The private column criteria of family.Child should emit an ordinary nested ActiveRecord where.");
  }
  for (const [path, line] of [["source", 29], ["built", 33]]) {
    const name = `invalid_private_value_${path}`;
    const privateValue = compile(join(workRoot, `nested_${name}`), [join(nestedRoot, name)], nestedSource);
    const privateOutput = `${privateValue.stdout}\n${privateValue.stderr}`;
    const privateLine = privateOutput.split("\n").find((candidate) => candidate.includes("String should be Null<family._Child.Grade>"));
    if (privateValue.status === 0 || privateLine == null || !privateLine.includes(join(name, "family", "Child.hx") + `:${line}:`)) {
      process.stderr.write(privateOutput);
      fail(`A String for the private Grade column (${path} path) should fail at the query with the private column type.`);
    }
  }

  const wrongValue = compile(join(workRoot, "nested_invalid_value"), [join(nestedRoot, "invalid_value")], nestedSource);
  const wrongOutput = `${wrongValue.stdout}\n${wrongValue.stderr}`;
  const wrongLine = wrongOutput.split("\n").find((line) => line.includes("String should be Null<catalog.ItemKind>"));
  if (wrongValue.status === 0 || wrongLine == null || !wrongLine.includes(join("invalid_value", "reports", "OwnerQueries.hx") + ":8:")) {
    process.stderr.write(wrongOutput);
    fail("A String for the enum column in nested criteria should fail at the query with the column type catalog.ItemKind.");
  }

  const untypedValue = compile(join(workRoot, "nested_invalid_untyped_value"), [join(nestedRoot, "invalid_untyped_value")], nestedSource);
  const untypedValueOutput = `${untypedValue.stdout}\n${untypedValue.stderr}`;
  const untypedValueLine = untypedValueOutput.split("\n").find((line) => line.includes("Int should be Null<String>"));
  if (untypedValue.status === 0 || untypedValueLine == null || !untypedValueLine.includes(join("invalid_untyped_value", "reports", "OwnerQueries.hx") + ":9:")) {
    process.stderr.write(untypedValueOutput);
    fail("An Int for the untyped String column `tier` should fail at the query.");
  }

  const untypedExpression = compile(join(workRoot, "nested_untyped_expression"), [join(nestedRoot, "untyped_expression")], nestedSource);
  const untypedExpressionOutput = `${untypedExpression.stdout}\n${untypedExpression.stderr}`;
  const untypedExpressionLine = untypedExpressionOutput.split("\n").find((line) => line.includes("[RHX2016] @:railsColumn tier has no declared type"));
  if (untypedExpression.status !== 0 || untypedExpressionLine == null || !untypedExpressionLine.includes("Warning")
    || !untypedExpressionLine.includes(join("untyped_expression", "accounts", "Owner.hx") + ":16:")) {
    process.stderr.write(untypedExpressionOutput);
    fail("A column without a type and with a non-literal initializer should compile with warning RHX2016 at the field.");
  }

  const unresolvedDirs = [join(nestedRoot, "unresolved_type")];
  const warning = compile(join(workRoot, "nested_unresolved"), unresolvedDirs, nestedSource);
  const warningOutput = `${warning.stdout}\n${warning.stderr}`;
  const warningLine = warningOutput.split("\n").find((line) => line.includes("[RHX2016]"));
  if (warning.status !== 0 || warningLine == null || !warningLine.includes("Warning") || !warningLine.includes("column Item.mood")
    || !warningLine.includes(join("unresolved_type", "catalog", "Item.hx") + ":22:")) {
    process.stderr.write(warningOutput);
    fail("A column type that only an import.hx names, in a model that is read from its source, should compile with warning RHX2016 at the column.");
  }

  const strict = compile(join(workRoot, "nested_unresolved_strict"), unresolvedDirs, nestedSource, ["reflaxe_ruby_strict_model_column_types"]);
  const strictOutput = `${strict.stdout}\n${strict.stderr}`;
  const strictLine = strictOutput.split("\n").find((line) => line.includes("[RHX2016]"));
  if (strict.status === 0 || strictLine == null || strictLine.includes("Warning")) {
    process.stderr.write(strictOutput);
    fail("-D reflaxe_ruby_strict_model_column_types should turn RHX2016 into a compile error.");
  }
  return 8;
}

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
function compile(outputDir, overrideDirs, baseDir = sourceDir, defines = []) {
  const result = spawnSync("haxe", [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_strict_examples",
    "-D",
    "reflaxe_ruby_rails",
    ...defines.flatMap((define) => ["-D", define]),
    "-cp",
    join(root, "src"),
    "-cp",
    baseDir,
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

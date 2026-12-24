#!/usr/bin/env node

// Form choices from database rows, enums, and lists (haxe_ruby-5ef1.73).
//
// The snapshot case `rails_form_choices` owns the generated ERB, and
// test/fixtures/negative/rails_views/form_choice_* own the errors. This smoke
// owns what only a running app shows: `runtime.rb` renders each form in Rails,
// picks labels as a person does, posts the form, and reads the stored columns.
// Without the gems the run is skipped; REQUIRE_RAILS=1 makes it mandatory.

const { existsSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { runWithActiveRecord } = require("./lib/active-record-sqlite");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_form_choices");
const workRoot = join(root, "test", ".generated", "rails_form_choices");
// The number of `check` calls in runtime.rb.
const expectedRuntimeChecks = 21;

rmSync(workRoot, { force: true, recursive: true });
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
const compile = spawnSync("haxe", [
  "-D", `ruby_output=${workRoot}`, "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails", "-D", "reflaxe_ruby_strict_types",
  "-cp", join(root, "src"), "-cp", join(fixtureRoot, "src_haxe"), "-cp", reflaxeSrc,
  "--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()",
  "--macro", 'include("views")', "-main", "Main",
], { cwd: root, encoding: "utf8" });
if (compile.status !== 0 || compile.stderr.trim() !== "") fail(`the fixture must compile without a message:\n${compile.stderr}`);

const checks = runWithActiveRecord({
  workRoot,
  rails: true,
  args: [join(fixtureRoot, "runtime.rb"), workRoot],
  expectedChecks: expectedRuntimeChecks,
  fail,
});
const runtime = checks === null ? "runtime skipped: Rails/SQLite is unavailable, set REQUIRE_RAILS=1 to require it" : `${checks} runtime checks`;
console.log(`[rails-form-choices] OK (${runtime})`);

function fail(message) {
  console.error(`[rails-form-choices] ${message}`);
  process.exit(1);
}

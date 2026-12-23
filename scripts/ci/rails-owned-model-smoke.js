#!/usr/bin/env node

// Rails-owned model smoke (`@:railsModel extern class`).
//
// The snapshot case `rails_owned_model` owns the generated controller and ERB
// shape. This smoke owns what a snapshot cannot show:
//   1. The compile succeeds over an output tree that already has hand-written
//      `app/models/post.rb` and `app/models/comment.rb`. Both files keep their
//      bytes, and neither the RailsHx manifest nor Reflaxe's file list claims
//      a file under `app/models`.
//   2. Validation still fails closed. An unknown column in a criteria object
//      or a field ref is a compile error at the user's source.
//   3. A method body, a callback, or a validation on a Rails-owned model is a
//      compile error that names the mode, at the declaration. For a namespaced
//      model the diagnostic names the file under its namespace directory
//      (`app/models/billing/invoice.rb`), which no snapshot shows.
//   4. `@:railsClassMacro` on a Rails-owned model has no file to go to. That
//      is warning RHX2046, and an error under
//      -D reflaxe_ruby_strict_rails_owned_models.

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_owned_model");
const sourceDir = join(fixtureRoot, "src_haxe");
const workRoot = join(root, "test", ".generated", "rails_owned_model");
const modeDiagnostic = "Post is a Rails-owned model (`extern` with @:railsModel): RailsHx emits no Ruby for it and app/models/post.rb stays the source of truth.";
const namespacedModeDiagnostic =
  "Invoice is a Rails-owned model (`extern` with @:railsModel): RailsHx emits no Ruby for it and app/models/billing/invoice.rb stays the source of truth.";

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source.");
}
rmSync(workRoot, { force: true, recursive: true });

// 1. Hand-written Rails models stay untouched and unclaimed.
const handWritten = {
  "app/models/post.rb": "class Post < ApplicationRecord\n  has_many :comments, inverse_of: :post\n\n  def headline\n    title.upcase\n  end\nend\n",
  "app/models/comment.rb": "class Comment < ApplicationRecord\n  belongs_to :post\nend\n",
};
const out = join(workRoot, "out");
for (const [path, content] of Object.entries(handWritten)) {
  mkdirSync(join(out, "app", "models"), { recursive: true });
  writeFileSync(join(out, path), content);
}
const compiled = compile(out, []);
if (compiled.status !== 0) {
  process.stdout.write(compiled.stdout);
  process.stderr.write(compiled.stderr);
  fail("Compiling Haxe code over Rails-owned models failed.");
}
// Haxe warns (and drops the body) when an extern class member has an
// expression. The generated query stubs must be real extern declarations.
if (`${compiled.stdout}\n${compiled.stderr}`.includes("WExternWithExpr")) {
  process.stderr.write(compiled.stderr);
  fail("The Rails-owned model contract produced extern-with-expression warnings.");
}
for (const [path, content] of Object.entries(handWritten)) {
  if (readFileSync(join(out, path), "utf8") !== content) {
    fail(`${path} is Rails-owned but the compile changed it.`);
  }
}
for (const ledger of [".railshx/manifest.json", "_GeneratedFiles.json"]) {
  const text = readFileSync(join(out, ledger), "utf8");
  if (text.includes("app/models/")) {
    fail(`${ledger} claims a file under app/models for a Rails-owned model.`);
  }
}
const controller = readFileSync(join(out, "app", "controllers", "post_reports_controller.rb"), "utf8");
for (const expected of [
  "Post.where(is_published: true).includes(:comments).order(title: :asc).limit(20).to_a",
  "Comment.where(post_id: post.id).pluck(:author)",
  "Post.create(attrs)",
]) {
  if (!controller.includes(expected)) {
    process.stdout.write(controller);
    fail(`Generated controller does not call the Rails-owned model as expected: ${expected}`);
  }
}

// 2 and 3. Each invalid directory replaces one module of the fixture.
const invalidCases = [
  { name: "unknown_criteria_column", diagnostic: "has extra field isPublishd", location: join("controllers", "PostReportsController.hx") + ":13:" },
  { name: "unknown_field_ref", diagnostic: "has no field titel", location: join("controllers", "PostReportsController.hx") + ":13:" },
  {
    name: "method_body",
    diagnostic: `${modeDiagnostic} The method headline has a body, which would never run.`,
    location: join("models", "Post.hx") + ":20:",
  },
  {
    name: "callback",
    diagnostic: `${modeDiagnostic} @:beforeSave on normalizeTitle declares a callback that only an emitted model can carry. Declare it in app/models/post.rb.`,
    location: join("models", "Post.hx") + ":22:",
  },
  {
    name: "validation",
    diagnostic: `${modeDiagnostic} @:validates on titleValidation declares a validation that only an emitted model can carry. Declare it in app/models/post.rb.`,
    location: join("models", "Post.hx") + ":22:",
  },
  {
    // `Main` does not reach this module, so the compile names it.
    name: "namespaced_validation",
    modules: ["models.billing.Invoice"],
    diagnostic: `${namespacedModeDiagnostic} @:validates on numberValidation declares a validation that only an emitted model can carry. Declare it in app/models/billing/invoice.rb.`,
    location: join("models", "billing", "Invoice.hx") + ":17:",
  },
];
for (const testCase of invalidCases) {
  const invalidOut = join(workRoot, `invalid_${testCase.name}`);
  const result = compile(invalidOut, [join(fixtureRoot, "invalid", testCase.name)], testCase.modules ?? []);
  const output = `${result.stdout}\n${result.stderr}`;
  if (result.status === 0) {
    fail(`Invalid Rails-owned model fixture ${testCase.name} compiled successfully.`);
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

// 4. A class macro is reported at the metadata.
for (const strict of [false, true]) {
  const macroOut = join(workRoot, `class_macro_${strict ? "strict" : "warning"}`);
  const result = compile(macroOut, [join(fixtureRoot, "invalid", "class_macro")], strict ? ["-D", "reflaxe_ruby_strict_rails_owned_models"] : []);
  const output = `${result.stdout}\n${result.stderr}`;
  const expected = `${join("class_macro", "models", "Post.hx")}:8: characters 1-18 : ${strict ? "" : "Warning : "}[RHX2046] ` +
    "@:railsClassMacro adds nothing to app/models/post.rb: Post is a Rails-owned model (`extern` with @:railsModel), so RailsHx emits no Ruby for it. " +
    "Call `acts_as_list` in that file and remove the metadata here.";
  if ((result.status !== 0) !== strict || !output.includes(expected)) {
    process.stderr.write(output);
    fail(`@:railsClassMacro on a Rails-owned model: expected ${strict ? "the error" : "the warning"} ${expected}`);
  }
  if (existsSync(join(macroOut, "app", "models"))) {
    fail("@:railsClassMacro on a Rails-owned model wrote a file under app/models.");
  }
}

console.log(`[rails-owned-model] OK (${invalidCases.length} negative fixtures)`);

// Later class paths win in Haxe, so an override directory replaces the
// matching module of the base fixture. `modules` are type paths that the
// compile adds to the modules that `Main` reaches.
function compile(outputDir, overrideDirs, modules = []) {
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
    ...modules,
  ], { cwd: root, encoding: "utf8" });
  if (result.error) {
    fail(`haxe failed to start: ${result.error.message}`);
  }
  return result;
}

function fail(message) {
  console.error(`[rails-owned-model] ${message}`);
  process.exit(1);
}

#!/usr/bin/env node

const { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { tmpdir } = require("node:os");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = mkdtempSync(join(tmpdir(), "railshx-template-test."));

try {
  run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "template.rb"),
    "controllers/todos/_card",
    "--output",
    outputDir,
    "--locals",
    "title:String,count:Int",
  ]);

  run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "test.rb"),
    "models/todo",
    "--output",
    outputDir,
    "--description",
    "generated model test uses typed assertions",
  ]);

  run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "test.rb"),
    "controllers/todos_request",
    "--type",
    "request",
    "--output",
    outputDir,
    "--description",
    "generated request test uses typed request helpers",
  ]);

  mkdirSync(join(outputDir, "spec"), { recursive: true });
  writeFileSync(join(outputDir, "spec", "rails_helper.rb"), "# rspec marker\n");
  run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "test.rb"),
    "models/comment",
    "--output",
    outputDir,
    "--adapter",
    "rspec",
    "--description",
    "generated model spec uses typed expectations",
  ]);
  run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "test.rb"),
    "controllers/comments_request",
    "--type",
    "request",
    "--output",
    outputDir,
    "--adapter",
    "auto",
    "--description",
    "generated request spec uses typed request helpers",
  ]);

  expectUncompiledTestHint();

  expectFile("src_haxe/views/controllers/todos/CardView.hx", [
    "package views.controllers.todos;",
    "typedef CardLocals = {",
    "var title:String;",
    "var count:Int;",
    '@:railsTemplate("controllers/todos/_card")',
    '@:railsTemplateAst("render")',
    "(Template.of(CardView)",
    "return <article class=\"railshx-generated-partial\">",
  ]);

  expectFile("test_haxe/models/TodoHaxeTest.hx", [
    "package test_haxe.models;",
    'import rails.test.ModelTestCase;',
    '@:railsTest("models/todo_haxe_test")',
    "class TodoHaxeTest extends ModelTestCase",
    "@:railsTests",
    'test("generated model test uses typed assertions", () -> {',
    "truthy(true);",
  ]);

  expectFile("test_haxe/controllers/TodosRequestHaxeTest.hx", [
    "package test_haxe.controllers;",
    "import rails.test.Request.*;",
    "import rails.test.RequestTestCase;",
    '@:railsTest("controllers/todos_request_haxe_test")',
    "class TodosRequestHaxeTest extends RequestTestCase",
    'test("generated request test uses typed request helpers", () -> {',
    'get("/");',
    "assertResponse(rails.action_controller.Status.ok);",
  ]);

  expectFile("test_haxe/models/CommentHaxeSpec.hx", [
    "package test_haxe.models;",
    'import rails.test.ModelTestCase;',
    '@:railsTestAdapter("rails.rspec")',
    '@:railsTest("models/comment_haxe_spec")',
    "class CommentHaxeSpec extends ModelTestCase",
    'test("generated model spec uses typed expectations", () -> {',
    "truthy(true);",
  ]);

  expectFile("test_haxe/controllers/CommentsRequestHaxeSpec.hx", [
    "package test_haxe.controllers;",
    "import rails.test.Request.*;",
    "import rails.test.RequestTestCase;",
    '@:railsTestAdapter("rails.rspec")',
    '@:railsTest("controllers/comments_request_haxe_spec")',
    "class CommentsRequestHaxeSpec extends RequestTestCase",
    'test("generated request spec uses typed request helpers", () -> {',
    'get("/");',
    "assertResponse(rails.action_controller.Status.ok);",
  ]);

  const manifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
  for (const [output, kind, source] of [
    ["src_haxe/views/controllers/todos/CardView.hx", "haxe_view_source", "hxruby:template"],
    ["test_haxe/models/TodoHaxeTest.hx", "haxe_test_source", "hxruby:test"],
    ["test_haxe/controllers/TodosRequestHaxeTest.hx", "haxe_test_source", "hxruby:test"],
    ["test_haxe/models/CommentHaxeSpec.hx", "haxe_test_source", "hxruby:test"],
    ["test_haxe/controllers/CommentsRequestHaxeSpec.hx", "haxe_test_source", "hxruby:test"],
  ]) {
    const entry = manifest.outputs.find((candidate) => candidate.output === output);
    if (!entry || entry.kind !== kind || entry.source !== source || !entry.sha256) {
      fail(`manifest missing ${output} ${kind} ${source}`);
    }
  }

  const unsafeTemplate = run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "template.rb"),
    "../bad",
    "--output",
    outputDir,
  ], { allowFailure: true });
  if (unsafeTemplate.status === 0 || !unsafeTemplate.stderr.includes("template PATH must be a safe relative path")) {
    fail("template generator did not fail closed on unsafe path");
  }

  const unsafeTest = run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "test.rb"),
    "models/bad.test",
    "--output",
    outputDir,
  ], { allowFailure: true });
  if (unsafeTest.status === 0 || !unsafeTest.stderr.includes("Test name must use safe Rails path characters")) {
    fail("test generator did not fail closed on unsafe test path");
  }

  writeBuildFile();
  compileGeneratedSources();
  expectFile("ruby/test/generated/models/todo_haxe_test.rb", [
    'require "test_helper"',
    "class TodoHaxeTest < ActiveSupport::TestCase",
    'test "generated model test uses typed assertions" do',
    "assert(true)",
  ]);
  expectFile("ruby/spec/generated/models/comment_haxe_spec.rb", [
    'require "rails_helper"',
    'RSpec.describe "CommentHaxeSpec", type: :model do',
    'it "generated model spec uses typed expectations" do',
    "expect(true).to be_truthy",
  ]);
  expectFile("ruby/spec/generated/controllers/comments_request_haxe_spec.rb", [
    'require "rails_helper"',
    'RSpec.describe "CommentsRequestHaxeSpec", type: :request do',
    'it "generated request spec uses typed request helpers" do',
    'get("/")',
    "expect(response).to have_http_status(:ok)",
  ]);
  compileNegative("InvalidAdapter", [
    "import rails.test.Assert.*;",
    "import rails.test.Dsl.*;",
    "import rails.test.ModelTestCase;",
    "",
    '@:railsTestAdapter("rails.unknown")',
    '@:railsTest("models/bad_haxe_test")',
    "class InvalidAdapter extends ModelTestCase {",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("bad adapter", () -> truthy(true));',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), '@:railsTestAdapter must be "rails.minitest" or "rails.rspec".');
  compileNegative("RspecPathMismatch", [
    "import rails.test.Assert.*;",
    "import rails.test.Dsl.*;",
    "import rails.test.ModelTestCase;",
    "",
    '@:railsTestAdapter("rails.rspec")',
    '@:railsTest("models/bad_haxe_test")',
    "class RspecPathMismatch extends ModelTestCase {",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("bad path", () -> truthy(true));',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), "path must end with _spec or _spec.rb");
  compileNegative("DuplicateRailsTestPath", [
    "import rails.test.Assert.*;",
    "import rails.test.ModelTestCase;",
    "",
    "class DuplicateRailsTestPath {",
    "\tstatic function main():Void {",
    "\t\tvar first:Class<FirstDuplicateRailsTest> = null;",
    "\t\tvar second:Class<SecondDuplicateRailsTest> = null;",
    "\t}",
    "}",
    "",
    '@:railsTest("models/duplicate_haxe_test")',
    "class FirstDuplicateRailsTest extends ModelTestCase {",
    '\t@:test("first duplicate")',
    "\tpublic function first():Void {",
    "\t\ttruthy(true);",
    "\t}",
    "}",
    "",
    '@:railsTest("models/duplicate_haxe_test")',
    "class SecondDuplicateRailsTest extends ModelTestCase {",
    '\t@:test("second duplicate")',
    "\tpublic function second():Void {",
    "\t\ttruthy(true);",
    "\t}",
    "}",
    "",
  ].join("\n"), "@:railsTest emits duplicate test/spec file test/generated/models/duplicate_haxe_test.rb");
} finally {
  rmSync(outputDir, { force: true, recursive: true });
}

function writeBuildFile() {
  const reflaxeSrc = reflaxeCandidates.find((candidate) => existsSync(join(candidate, "reflaxe", "ReflectCompiler.hx")));
  if (!reflaxeSrc) {
    fail("Unable to find vendored Reflaxe source for generator smoke compile");
  }
  const content = [
    "-cp .",
    "-cp src_haxe",
    `-cp ${root}/std`,
    `-cp ${root}/src`,
    `-cp ${reflaxeSrc}`,
    "-D reflaxe_runtime",
    "-D reflaxe_ruby_rails",
    `-D ruby_output=${outputDir}/ruby`,
    "--macro reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro reflaxe.ruby.CompilerInit.Start()",
    "-main Main",
    "",
  ].join("\n");
  writeFileSync(join(outputDir, "build.hxml"), content);
  writeFileSync(join(outputDir, "src_haxe", "Main.hx"), [
    "import views.controllers.todos.CardView;",
    "import test_haxe.models.TodoHaxeTest;",
    "import test_haxe.models.CommentHaxeSpec;",
    "import test_haxe.controllers.TodosRequestHaxeTest;",
    "import test_haxe.controllers.CommentsRequestHaxeSpec;",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tvar view:Class<CardView> = null;",
    "\t\tvar modelTest:Class<TodoHaxeTest> = null;",
    "\t\tvar modelSpec:Class<CommentHaxeSpec> = null;",
    "\t\tvar requestTest:Class<TodosRequestHaxeTest> = null;",
    "\t\tvar requestSpec:Class<CommentsRequestHaxeSpec> = null;",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function compileGeneratedSources() {
  run("haxe", ["build.hxml"], { cwd: outputDir });
}

function compileNegative(className, source, expectedError) {
  const dir = join(outputDir, "negative", className);
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, `${className}.hx`), source);
  const content = [
    `-cp ${dir}`,
    `-cp ${root}/std`,
    `-cp ${root}/src`,
    `-cp ${reflaxeCandidates.find((candidate) => existsSync(join(candidate, "reflaxe", "ReflectCompiler.hx")))}`,
    "-D reflaxe_runtime",
    "-D reflaxe_ruby_rails",
    `-D ruby_output=${outputDir}/negative-ruby/${className}`,
    "--macro reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro reflaxe.ruby.CompilerInit.Start()",
    `-main ${className}`,
    "",
  ].join("\n");
  writeFileSync(join(dir, "build.hxml"), content);
  const result = run("haxe", ["build.hxml"], { cwd: dir, allowFailure: true });
  const output = `${result.stdout}\n${result.stderr}`;
  if (result.status === 0 || !output.includes(expectedError)) {
    fail(`negative compile ${className} did not report ${expectedError}`);
  }
}

function expectFile(relative, snippets) {
  const path = join(outputDir, relative);
  if (!existsSync(path)) {
    fail(`missing generated file ${relative}`);
  }
  const content = readFileSync(path, "utf8");
  for (const snippet of snippets) {
    if (!content.includes(snippet)) {
      fail(`${relative} missing expected snippet: ${snippet}`);
    }
  }
}

// A generated test that no source imports is compiled only when build.hxml
// includes its package. Without the line the compile passes and writes no test
// file, so `bin/rails test` runs nothing for it. Nothing fails later, so the
// generator must say it. With the line (written by hxruby:install) it is quiet.
// The proof that Rails runs such a test is in rails-app-generator-smoke.js.
function expectUncompiledTestHint() {
  const appDir = mkdtempSync(join(tmpdir(), "railshx-test-hint."));
  try {
    const generate = (name) => run("ruby", ["-I", join(root, "lib"), join(root, "scripts", "rails", "test.rb"), name, "--output", appDir]);
    writeFileSync(join(appDir, "build.hxml"), "-cp src_haxe\n-main Main\n");
    const withoutInclude = generate("models/first");
    if (!withoutInclude.stdout.includes('Add the line `--macro include("test_haxe")` to build.hxml') || !withoutInclude.stdout.includes("import test_haxe.models.FirstHaxeTest")) {
      process.stdout.write(withoutInclude.stdout);
      fail("hxruby:test did not explain that build.hxml does not compile the new test");
    }
    writeFileSync(join(appDir, "build.hxml"), '-cp src_haxe\n--macro include("test_haxe")\n-main Main\n');
    const withInclude = generate("models/second");
    if (withInclude.stdout.includes("[rails:test]")) {
      process.stdout.write(withInclude.stdout);
      fail("hxruby:test printed the build.hxml hint for a build that includes test_haxe");
    }
  } finally {
    rmSync(appDir, { force: true, recursive: true });
  }
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd || root,
    env: options.env || process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status || 1);
  }
  return result;
}

function fail(message) {
  console.error(`[template-test-generator] ERROR: ${message}`);
  process.exit(1);
}

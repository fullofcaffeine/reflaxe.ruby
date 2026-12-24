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
    "callers use `Template.of(CardView)`, which carries",
    "`CardLocals`, so missing/renamed view classes",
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
  expectTestHelperRules();
  expectInheritedHelperRules();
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

// The functions of a @:railsTest class that its tests reach become private
// methods of the Rails test class (RailsTestHelpers, haxe_ruby-5ef1.40).
// `npm run test:snapshots` owns the emitted text and the Rails lanes run it.
// This checks the rules around it: a reached use of a variable with an
// initial value, or of another test class's helper, is an error at that use
// (the old output raised NameError or NoMethodError there), and a function that no test
// reaches is still not emitted, so a class whose unused helper touches a
// variable compiles as before.
function expectTestHelperRules() {
  const header = ["import rails.test.Assert.*;", "import rails.test.Dsl.*;", "import rails.test.ModelTestCase;", ""];
  compileNegative("StaticVariableInRailsTest", [
    ...header,
    '@:railsTest("models/static_variable_haxe_test")',
    "class StaticVariableInRailsTest extends ModelTestCase {",
    "\tstatic var calls:Int = 0;",
    "\tstatic function bump():Int {",
    "\t\treturn ++calls;",
    "\t}",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("counts calls", () -> equal(1, bump()));',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), ["StaticVariableInRailsTest.hx:9:", "[RHX2026] Static variable StaticVariableInRailsTest.calls has no storage in the generated Rails test."]);
  compileNegative("InstanceVariableInRailsTest", [
    ...header,
    '@:railsTest("models/instance_variable_haxe_test")',
    "class InstanceVariableInRailsTest extends ModelTestCase {",
    "\tvar seen:Int = 1;",
    '\t@:test("stores a value")',
    "\tpublic function storesValue():Void {",
    "\t\tseen = 1;",
    "\t\tequal(1, seen);",
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), ["InstanceVariableInRailsTest.hx:10:", "[RHX2026] Instance variable InstanceVariableInRailsTest.seen has no storage"]);
  compileNegative("HelperOfOtherRailsTest", [
    ...header,
    '@:railsTest("models/shared_haxe_test")',
    "class SharedRailsTest extends ModelTestCase {",
    "\tpublic static function answer():Int {",
    "\t\treturn 42;",
    "\t}",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("answers", () -> equal(42, answer()));',
    "\t}",
    "}",
    "",
    '@:railsTest("models/helper_of_other_haxe_test")',
    "class HelperOfOtherRailsTest extends ModelTestCase {",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("borrows a helper", () -> equal(42, SharedRailsTest.answer()));',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), ["HelperOfOtherRailsTest.hx:20:", "[RHX2027] SharedRailsTest.answer belongs to another @:railsTest class, so HelperOfOtherRailsTest cannot use it."]);

  const accepted = compileFixture("UnusedHelperRailsTest", [
    ...header,
    '@:railsTest("models/unused_helper_haxe_test")',
    "class UnusedHelperRailsTest extends ModelTestCase {",
    "\tstatic var calls:Int = 0;",
    "\tstatic function bump():Int {",
    "\t\treturn ++calls;",
    "\t}",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("needs no helper", () -> truthy(true));',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"));
  if (accepted.result.status !== 0) {
    process.stdout.write(accepted.output);
    fail("a @:railsTest class whose unused helper uses a static variable must keep compiling");
  }
  const acceptedRuby = readFileSync(join(accepted.rubyOutput, "test", "generated", "models", "unused_helper_haxe_test.rb"), "utf8");
  if (acceptedRuby.includes("private") || acceptedRuby.includes("def bump")) {
    fail(`a helper that no test reaches must not be emitted:\n${acceptedRuby}`);
  }
}

// A @:railsTest class may extend a Haxe base class. The generated Rails test
// class extends the Rails test case, not that base, so the functions that the
// tests reach in the base become private methods of the test class too, the
// nearest override first (RailsTestHelpers, haxe_ruby-5ef1.47). The
// `rails_test_adapters` snapshot owns the emitted text, and `test:scaffold-cli`
// with REQUIRE_RAILS=1 runs it with Minitest and RSpec. This checks the rules
// around it: a variable of the base and a `super` call are errors at the use,
// as are two reached functions with one Ruby name (the old output raised
// NoMethodError or NameError there); a base that extends a `rails.test` class
// gets no Ruby file of its own, since its superclass has no Ruby constant; a
// base without one keeps its Ruby class for its static members; and a base
// function that no test reaches is not emitted.
function expectInheritedHelperRules() {
  const header = ["import rails.test.Assert.*;", "import rails.test.Dsl.*;", "import rails.test.ModelTestCase;", ""];
  compileNegative("BaseVariableRailsTest", [
    ...header,
    "class RememberingBase extends ModelTestCase {",
    "\tvar seen:Int = 0;",
    "\tfunction remember(value:Int):Int {",
    "\t\tseen = value;",
    "\t\treturn value;",
    "\t}",
    "}",
    "",
    '@:railsTest("models/base_variable_haxe_test")',
    "class BaseVariableRailsTest extends RememberingBase {",
    '\t@:test("remembers")',
    "\tpublic function remembers():Void {",
    "\t\tequal(1, remember(1));",
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), ["BaseVariableRailsTest.hx:8:", "[RHX2026] Instance variable RememberingBase.seen has no storage in the generated Rails test."]);
  compileNegative("SuperCallRailsTest", [
    ...header,
    "class GreetingBase extends ModelTestCase {",
    "\tfunction greeting():String {",
    '\t\treturn "hello";',
    "\t}",
    "}",
    "",
    '@:railsTest("models/super_call_haxe_test")',
    "class SuperCallRailsTest extends GreetingBase {",
    "\toverride function greeting():String {",
    '\t\treturn super.greeting().toUpperCase();',
    "\t}",
    '\t@:test("greets")',
    "\tpublic function greets():Void {",
    '\t\tequal("HELLO", greeting());',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), ["SuperCallRailsTest.hx:14:", "[RHX2030] A test of SuperCallRailsTest calls GreetingBase.greeting through super."]);
  compileNegative("NameConflictRailsTest", [
    ...header,
    "class MakerBase extends ModelTestCase {",
    "\tstatic function make():Int {",
    "\t\treturn 1;",
    "\t}",
    "}",
    "",
    '@:railsTest("models/name_conflict_haxe_test")',
    "class NameConflictRailsTest extends MakerBase {",
    "\tstatic function make():Int {",
    "\t\treturn 2;",
    "\t}",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("makes", () -> equal(3, make() + MakerBase.make()));',
    "\t}",
    "\tstatic function main():Void {}",
    "}",
    "",
  ].join("\n"), ["NameConflictRailsTest.hx:18:", "[RHX2030] NameConflictRailsTest.make and MakerBase.make would both be the private method `make`"]);

  const accepted = compileFixture("InheritedHelperRailsTest", [
    ...header,
    "class PlainHelpers {",
    '\tpublic static var prefix:String = "plain";',
    "\tpublic function new() {}",
    "\tpublic static function shout(text:String):String {",
    "\t\treturn text.toUpperCase();",
    "\t}",
    "\tfunction doubled(value:Int):Int {",
    "\t\treturn value * 2;",
    "\t}",
    "}",
    "",
    "class CountingBase extends ModelTestCase {",
    "\tstatic var calls:Int = 0;",
    "\tstatic function bump():Int {",
    "\t\treturn ++calls;",
    "\t}",
    "\tstatic function tripled(value:Int):Int {",
    "\t\treturn value * 3;",
    "\t}",
    "}",
    "",
    '@:railsTest("models/plain_base_haxe_test")',
    "class PlainBaseRailsTest extends PlainHelpers {",
    '\t@:test("uses a base with a Ruby class")',
    "\tpublic function usesPlainBase():Void {",
    '\t\tequal("PLAIN", PlainHelpers.shout(PlainHelpers.prefix));',
    "\t\tequal(4, doubled(2));",
    "\t}",
    "}",
    "",
    '@:railsTest("models/inherited_helper_haxe_test")',
    "class InheritedHelperRailsTest extends CountingBase {",
    "\t@:railsTests",
    "\tstatic function define():Void {",
    '\t\ttest("triples", () -> equal(6, CountingBase.tripled(2)));',
    "\t}",
    "\tstatic function main():Void {",
    "\t\tvar plain:Class<PlainBaseRailsTest> = null;",
    "\t}",
    "}",
    "",
  ].join("\n"));
  if (accepted.result.status !== 0) {
    process.stdout.write(accepted.output);
    fail("@:railsTest classes that extend Haxe base classes must compile");
  }
  const modelsDir = join(accepted.rubyOutput, "test", "generated", "models");
  const inherited = readFileSync(join(modelsDir, "inherited_helper_haxe_test.rb"), "utf8");
  if (!inherited.includes("    assert_equal(6, self.tripled(2))\n") || !inherited.includes("  private\n  def tripled(value)\n")
    || inherited.includes("def bump")) {
    fail(`a reached static helper of a test-only base must be a private method, and an unreached one must not be emitted:\n${inherited}`);
  }
  if (existsSync(join(accepted.rubyOutput, "app", "lib", "railshx", "generated", "counting_base.rb"))) {
    fail("a Haxe base class that extends a rails.test class must get no Ruby file: its superclass has no Ruby constant");
  }
  const plain = readFileSync(join(modelsDir, "plain_base_haxe_test.rb"), "utf8");
  if (!plain.includes('    assert_equal("PLAIN", PlainHelpers.shout(PlainHelpers.prefix))\n') || !plain.includes("  private\n  def doubled(value)\n")
    || plain.includes("def shout")) {
    fail(`a base with its own Ruby class keeps it for its static members, and its reached instance helpers become private methods:\n${plain}`);
  }
  if (!existsSync(join(accepted.rubyOutput, "app", "lib", "railshx", "generated", "plain_helpers.rb"))) {
    fail("a Haxe base class that does not extend a rails.test class keeps its Ruby class");
  }
}

function compileFixture(className, source) {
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
  return { result, output: `${result.stdout}\n${result.stderr}`, rubyOutput: `${outputDir}/negative-ruby/${className}` };
}

// `expectedError` is one text, or a list of texts (such as the position and the message) that must all appear.
function compileNegative(className, source, expectedError) {
  const { result, output } = compileFixture(className, source);
  const expected = Array.isArray(expectedError) ? expectedError : [expectedError];
  if (result.status === 0 || !expected.every((text) => output.includes(text))) {
    process.stdout.write(output);
    fail(`negative compile ${className} did not report ${expected.join(" / ")}`);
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

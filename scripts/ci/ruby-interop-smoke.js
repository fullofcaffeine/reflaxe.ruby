#!/usr/bin/env node

// Owner of examples/ruby_interop (it absorbed examples/native_mapping and
// examples/ruby_call_shapes).
//
// The committed snapshot (test/snapshots/m1/ruby_interop) owns the exact
// generated text. This smoke checks what a snapshot cannot:
// - the generated Ruby runs against the committed Ruby side
//   (examples/ruby_interop/support) and prints test/fixtures/ruby_interop/expected.stdout;
// - the extern classes emit no Ruby file, and Haxe-only names never reach Ruby;
// - the Ruby-native call shapes below, matched loosely so that a renamed
//   local (`value__hx2`) does not fail them, survive an `UPDATE_SNAPSHOTS=1`
//   run that would accept a regression;
// - every file in examples/ruby_interop/negative fails to compile with the
//   error that the file names;
// - the implicit String <-> ruby.Symbol conversions (haxe_ruby-jlqg.71) reach
//   Ruby as the declared class (test/fixtures/ruby_interop/implicit_symbol);
// - a Ruby caller that passes a Symbol-key Hash to a generated method that
//   takes a structure reads its fields by default, and reads them as absent
//   under -D reflaxe_ruby_string_key_structures; a default write also
//   changes the Symbol key (haxe_ruby-d4ue.7, haxe_ruby-jlqg.98,
//   test/fixtures/ruby_interop/structure_keys);
// - Haxe code that takes a structure reads the values of a Struct, a
//   Data, an object with singleton accessors, or another Ruby object, and never runs a method that it
//   did not call; a camel-case field is the snake-case member of that object
//   for each read and write, and a compound write through Dynamic reads the
//   value, as every read does where the code needs the value
//   (haxe_ruby-jlqg.95, haxe_ruby-jlqg.96, haxe_ruby-jlqg.99,
//   haxe_ruby-jlqg.103, test/fixtures/ruby_interop/structure_objects). A call
//   of a member that holds a function runs that function, and a Ruby method
//   keeps its own argument count (haxe_ruby-jlqg.97, haxe_ruby-jlqg.105).
// - Reflection finds a `@:native` variable or method by its Haxe name and by
//   its Ruby name, and haxe.Json, haxe.Serializer, and Reflect.copy keep its
//   value (haxe_ruby-jlqg.39,
//   test/fixtures/ruby_interop/native_member_reflection).
// - A Haxe wildcard catch lets a Ruby exception outside StandardError through,
//   and a catch that names its extern gets it (haxe_ruby-jlqg.30,
//   test/fixtures/ruby_interop/native_exceptions).

const { cpSync, existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { checkNegativeFixtures } = require("./lib/negative-fixtures");

const root = resolve(__dirname, "..", "..");
const exampleDir = join(root, "examples", "ruby_interop");
const outputDir = join(root, "test", ".generated", "ruby_interop");
const negativeOutputRoot = join(root, "test", ".generated", "ruby_interop_negative");
// The implicit-conversion fixture lives outside the example so the example
// stays a short teaching file.
const implicitSymbolFixtureDir = join(root, "test", "fixtures", "ruby_interop", "implicit_symbol");
const implicitSymbolOutputDir = join(root, "test", ".generated", "ruby_interop_implicit_symbol");
const structureKeysFixtureDir = join(root, "test", "fixtures", "ruby_interop", "structure_keys");
const structureObjectsFixtureDir = join(root, "test", "fixtures", "ruby_interop", "structure_objects");
const structureKeysDefine = "reflaxe_ruby_string_key_structures";

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function fail(message) {
  console.error(message);
  process.exit(1);
}

rmSync(outputDir, { force: true, recursive: true });

if (!compileWithFirstAvailableReflaxe(exampleDir, outputDir)) {
  fail("Unable to compile ruby_interop through Reflaxe.");
}

for (const file of ["hxruby/core.rb", "main.rb", "run.rb"]) {
  if (!existsSync(join(outputDir, file))) {
    fail(`Expected generated Ruby file missing: ${join(outputDir, file)}`);
  }
}

// An extern describes Ruby that already exists, so it must not emit a class.
for (const file of ["shell_words.rb", "ruby_interop.rb", "ruby/json.rb"]) {
  if (existsSync(join(outputDir, file))) {
    fail(`Extern should not be emitted: ${file}`);
  }
}

const loaderRuby = readFileSync(join(outputDir, "hx_loader.rb"), "utf8");
assertOrdered(loaderRuby, [
  'require "json"',
  'require "shellwords"',
  'require_relative "./support/ruby_interop"',
  'require_relative "hxruby/core"',
  'require_relative "main"',
]);

const mainRuby = readFileSync(join(outputDir, "main.rb"), "utf8");
for (const expected of [
  // Std facade and library extern: direct calls on the Ruby constants.
  /JSON\.generate\(stats(?:__hx\d+)?\)/,
  /Shellwords\.split\("deploy --tag 'release candidate'"\)/,
  /Shellwords\.escape\("two words"\)/,
  // Keyword arguments.
  /RubyInterop\.describe\(name: "interop", count: 3\)/,
  /RubyInterop\.describe_optional\(name: "inline", count: 3\)/,
  /RubyInterop\.describe_optional\(name: "labeled", count: 4, label_text: "typed"\)/,
  /RubyInterop\.describe_optional\(count: stored(?:__hx\d+)?\["count"\], name: stored(?:__hx\d+)?\["name"\], \*\*\(stored(?:__hx\d+)?\.key\?\("label"\) \? \{label_text: stored(?:__hx\d+)?\["label"\]\} : \{\}\)\)/,
  /describe_value(?:__hx\d+)? = ->\(\*haxe_args(?:__hx\d+)?\) do/,
  /RubyInterop\.describe_optional\(count: keyword_options(?:__hx\d+)?\["count"\], name: keyword_options(?:__hx\d+)?\["name"\]/,
  /RubyInterop\.describe_details\(name: "interop", tags: \[:safe, :typed\], count: count(?:__hx\d+)?\)/,
  // Blocks.
  /RubyInterop\.each\(\[1, 2\]\) \{ \|value(?:__hx\d+)?\| puts\(HXRuby\.stringify\(value(?:__hx\d+)?\)\) \}/,
  /RubyInterop\.each\(\*haxe_args(?:__hx\d+)?, &callable_block(?:__hx\d+)?\)/,
  /RubyInterop\.with_options\(\[4, 5\], prefix: "interop", tags: \[:block\], count: count(?:__hx\d+)?\) do \|value(?:__hx\d+)?\|/,
  /Kernel\.print\("interop="\)/,
  // Symbols.
  /RubyInterop\.accept_symbol\(:ready\)/,
  /RubyInterop\.accept_symbol\(:"\\#\{literal\}"\)/,
  /dynamic_symbol_name(?:__hx\d+)? = "dynamic"/,
  /RubyInterop\.accept_symbol\(dynamic_symbol_name(?:__hx\d+)?\.to_sym\(\)\)/,
  /Kernel\.puts\("kernel"\)/,
]) {
  if (!expected.test(mainRuby)) {
    fail(`Expected interop shape missing from main.rb: ${expected}`);
  }
}
// The Haxe names must stay on the Haxe side: `@:native` maps each of them.
for (const unexpected of [/\bShellWords\b/, /\bJson\./, /acceptSymbol/, /describeDetails/, /describeOptional/, /withOptions/, /\blabel:/]) {
  if (unexpected.test(mainRuby)) {
    fail(`Unexpected Haxe-side name in generated Ruby: ${unexpected}`);
  }
}

cpSync(join(exampleDir, "support"), join(outputDir, "support"), { recursive: true });
const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
const expected = readFileSync(join(root, "test", "fixtures", "ruby_interop", "expected.stdout"), "utf8");
if (actual !== expected) {
  console.error("ruby_interop stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

const negativeCount = checkNegativeFixtures({
  label: "ruby_interop",
  fixtureDir: join(exampleDir, "negative"),
  outputRoot: negativeOutputRoot,
  compile: (mainClass, targetDir) => compileOnce(exampleDir, targetDir, mainClass),
});

checkImplicitSymbolConversions();
checkStructureKeys();
checkStructureObjects();
// Haxe finds a `@:native` member by its native name only, and has no Ruby
// exceptions, so these fixtures have their own expected stdout too.
checkExpectedOutput("native_member_reflection");
checkExpectedOutput("native_exceptions");

console.log(`[ruby-interop] OK (example run, ${negativeCount} negative fixtures, implicit Symbol fixture, structure key fixture in both modes)`);

// Generated shape and runtime result must both hold: the shape shows the direct
// Ruby lowering (no helper call), and the Ruby run shows which class arrived.
function checkImplicitSymbolConversions() {
  rmSync(implicitSymbolOutputDir, { force: true, recursive: true });
  if (!compileWithFirstAvailableReflaxe(implicitSymbolFixtureDir, implicitSymbolOutputDir)) {
    fail("Unable to compile the ruby_interop implicit_symbol fixture through Reflaxe.");
  }

  const fixtureRuby = readFileSync(join(implicitSymbolOutputDir, "main.rb"), "utf8");
  for (const expectedShape of [
    /SymbolProbe\.kind\(:ready\)/,
    /SymbolProbe\.kind\(:"needs quoting"\)/,
    /SymbolProbe\.kind\(dynamic_name(?:__hx\d+)?\.to_sym\(\)\)/,
    /stored(?:__hx\d+)? = :stored/,
    /SymbolProbe\.kind\(stored(?:__hx\d+)?\)/,
    /SymbolProbe\.tags\(tags: \[:fast, :typed, dynamic_name(?:__hx\d+)?\.to_sym\(\)\]\)/,
    /SymbolProbe\.string_kind\(stored(?:__hx\d+)?\.to_s\(\)\)/,
  ]) {
    if (!expectedShape.test(fixtureRuby)) {
      fail(`Expected implicit symbol shape missing from implicit_symbol main.rb: ${expectedShape}`);
    }
  }
  for (const forbiddenShape of [/SymbolProbe\.kind\("/, /SymbolImpl\.to_string/]) {
    if (forbiddenShape.test(fixtureRuby)) {
      fail(`Unconverted Symbol shape found in implicit_symbol main.rb: ${forbiddenShape}`);
    }
  }

  cpSync(join(implicitSymbolFixtureDir, "support"), join(implicitSymbolOutputDir, "support"), { recursive: true });
  const fixtureActual = run("ruby", [join(implicitSymbolOutputDir, "run.rb")]).stdout;
  const fixtureExpected = readFileSync(join(implicitSymbolFixtureDir, "expected.stdout"), "utf8");
  if (fixtureActual !== fixtureExpected) {
    console.error("ruby_interop implicit_symbol stdout mismatch");
    console.error(`expected: ${JSON.stringify(fixtureExpected)}`);
    console.error(`actual:   ${JSON.stringify(fixtureActual)}`);
    process.exit(1);
  }
}

// The default contract of a structure that Ruby code passes in: the field
// helpers also find Symbol keys, and a field of nil reads as null. The define
// trades that for direct String-key indexing. Each mode is checked by its
// generated shape (so the fixture keeps a structure that the define indexes)
// and by a Ruby run against its own expected stdout.
function checkStructureKeys() {
  const modes = [
    {
      label: "default",
      defines: [],
      expectedFile: "expected.stdout",
      shapes: [/HXRuby\.value_field\(draft, "title"\)/, /HXRuby\.set_field\(draft, "priority", /],
      forbidden: [/draft\["/],
    },
    {
      label: structureKeysDefine,
      defines: [structureKeysDefine],
      expectedFile: "expected_string_keys.stdout",
      shapes: [/draft\["title"\]/, /draft\["priority"\] = \(draft\["priority"\] \+ 1\)/],
      forbidden: [/HXRuby\.\w+_field\(draft/],
    },
  ];
  for (const mode of modes) {
    const outputDir = join(root, "test", ".generated", `ruby_interop_structure_keys_${mode.defines.length === 0 ? "default" : "string_keys"}`);
    rmSync(outputDir, { force: true, recursive: true });
    const result = compileOnce(structureKeysFixtureDir, outputDir, "Main", mode.defines);
    if (result.status !== 0) {
      reportHaxeFailure(result);
      fail(`Unable to compile the ruby_interop structure_keys fixture (${mode.label}).`);
    }
    const fixtureRuby = readFileSync(join(outputDir, "structure_keys.rb"), "utf8");
    for (const shape of mode.shapes) {
      if (!shape.test(fixtureRuby)) fail(`Expected structure field shape missing (${mode.label}): ${shape}`);
    }
    for (const shape of mode.forbidden) {
      if (shape.test(fixtureRuby)) fail(`Unexpected structure field shape (${mode.label}): ${shape}`);
    }
    cpSync(join(structureKeysFixtureDir, "support"), join(outputDir, "support"), { recursive: true });
    const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
    const expected = readFileSync(join(structureKeysFixtureDir, mode.expectedFile), "utf8");
    if (actual !== expected) {
      console.error(`ruby_interop structure_keys stdout mismatch (${mode.label})`);
      console.error(`expected: ${JSON.stringify(expected)}`);
      console.error(`actual:   ${JSON.stringify(actual)}`);
      process.exit(1);
    }
  }
}

// Ruby objects have no interpreter answer, so this fixture has its own expected
// stdout. test/differential/structure_reads_of_objects owns the Haxe values.
function checkStructureObjects() {
  const outputDir = join(root, "test", ".generated", "ruby_interop_structure_objects");
  rmSync(outputDir, { force: true, recursive: true });
  const result = compileOnce(structureObjectsFixtureDir, outputDir, "Main");
  if (result.status !== 0) {
    reportHaxeFailure(result);
    fail("Unable to compile the ruby_interop structure_objects fixture.");
  }
  cpSync(join(structureObjectsFixtureDir, "support"), join(outputDir, "support"), { recursive: true });
  const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
  const expected = readFileSync(join(structureObjectsFixtureDir, "expected.stdout"), "utf8");
  if (actual !== expected) {
    console.error("ruby_interop structure_objects stdout mismatch");
    console.error(`expected:\n${expected}`);
    console.error(`actual:\n${actual}`);
    process.exit(1);
  }
}

function checkExpectedOutput(fixture) {
  const fixtureDir = join(root, "test", "fixtures", "ruby_interop", fixture);
  const outputDir = join(root, "test", ".generated", `ruby_interop_${fixture}`);
  rmSync(outputDir, { force: true, recursive: true });
  const result = compileOnce(fixtureDir, outputDir, "Main");
  if (result.status !== 0) {
    reportHaxeFailure(result);
    fail(`Unable to compile the ruby_interop ${fixture} fixture.`);
  }
  const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
  const expected = readFileSync(join(fixtureDir, "expected.stdout"), "utf8");
  if (actual !== expected) {
    console.error(`ruby_interop ${fixture} stdout mismatch`);
    console.error(`expected:\n${expected}`);
    console.error(`actual:\n${actual}`);
    process.exit(1);
  }
}

function compileOnce(classPath, targetDir, mainClass, defines = []) {
  return run("haxe", [
    "-D",
    `ruby_output=${targetDir}`,
    "-D",
    "reflaxe_runtime",
    ...defines.flatMap((define) => ["-D", define]),
    "-cp",
    join(root, "src"),
    "-cp",
    classPath,
    "-cp",
    reflaxeCandidates[0],
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    mainClass,
  ], { allowFailure: true });
}

function compileWithFirstAvailableReflaxe(classPath, targetDir) {
  if (!existsSync(join(reflaxeCandidates[0], "reflaxe", "ReflectCompiler.hx"))) {
    return null;
  }
  const result = compileOnce(classPath, targetDir, "Main");
  if (result.status === 0) {
    return result;
  }
  reportHaxeFailure(result);
  return null;
}

function assertOrdered(haystack, needles) {
  let lastIndex = -1;
  for (const needle of needles) {
    const index = haystack.indexOf(needle);
    if (index === -1) {
      fail(`Missing expected line: ${needle}`);
    }
    if (index <= lastIndex) {
      fail(`Line out of order: ${needle}`);
    }
    lastIndex = index;
  }
}

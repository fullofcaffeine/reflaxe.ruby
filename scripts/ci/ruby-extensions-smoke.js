#!/usr/bin/env node

const { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "ruby_extensions");
const concernFixtureDir = join(root, "test", ".generated", "ruby_extensions_concern_src");
const concernOutputDir = join(root, "test", ".generated", "ruby_extensions_concern");
const failureFixtureDir = join(root, "test", ".generated", "ruby_extensions_failure_src");
const failureOutputDir = join(root, "test", ".generated", "ruby_extensions_failure");
const patchFailureFixtureDir = join(root, "test", ".generated", "ruby_extensions_patch_failure_src");
const patchFailureOutputDir = join(root, "test", ".generated", "ruby_extensions_patch_failure");
const patchOnlyFixtureDir = join(root, "test", ".generated", "ruby_extensions_patch_only_src");
const patchOnlyOutputDir = join(root, "test", ".generated", "ruby_extensions_patch_only");

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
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

rmSync(outputDir, { force: true, recursive: true });
rmSync(concernFixtureDir, { force: true, recursive: true });
rmSync(concernOutputDir, { force: true, recursive: true });
rmSync(failureFixtureDir, { force: true, recursive: true });
rmSync(failureOutputDir, { force: true, recursive: true });
rmSync(patchFailureFixtureDir, { force: true, recursive: true });
rmSync(patchFailureOutputDir, { force: true, recursive: true });
rmSync(patchOnlyFixtureDir, { force: true, recursive: true });
rmSync(patchOnlyOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for ruby_extensions.");
  process.exit(1);
}

compile(join(root, "examples", "ruby_extensions"), outputDir);

// The Ruby side is committed as examples/ruby_extensions/support/extensions.rb.
cpSync(join(root, "examples", "ruby_extensions", "support"), join(outputDir, "support"), { recursive: true });

for (const file of [
  "hxruby/core.rb",
  "haxe_authored_class_methods.rb",
  "haxe_authored_decorated.rb",
  "haxe_module_post.rb",
  "haxe_only_library.rb",
  "haxe_owned_post.rb",
  "haxe_raw_backed_post.rb",
  "main.rb",
  "run.rb",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    console.error(`Expected generated Ruby file missing: ${fullPath}`);
    process.exit(1);
  }
}

for (const file of ["legacy_post.rb", "sluggable_instance.rb", "slug_search_class_methods.rb", "string_monkey_patch.rb"]) {
  if (existsSync(join(outputDir, file))) {
    console.error(`Extern extension contract should not be emitted: ${file}`);
    process.exit(1);
  }
}

const runRuby = readFileSync(join(outputDir, "hx_loader.rb"), "utf8");
// run.rb loads class files in Haxe initialization order, not alphabetically,
// so this checks only the orders that Ruby needs: the support requires come
// first, and a Haxe-authored module loads before the class that includes or
// extends it. The other files only have to be present.
assertOrdered(runRuby, ['require_relative "./support/extensions"', 'require_relative "hxruby/core"', 'require_relative "haxe_authored_decorated"']);
for (const mixin of ["haxe_authored_class_methods", "haxe_authored_decorated"]) {
  assertOrdered(runRuby, ['require_relative "hxruby/core"', `require_relative "${mixin}"`, 'require_relative "haxe_module_post"']);
}
for (const file of ["haxe_only_library", "haxe_owned_post", "haxe_raw_backed_post", "main"]) {
  assertOrdered(runRuby, ['require_relative "hxruby/core"', `require_relative "${file}"`]);
}

const ownedRuby = readFileSync(join(outputDir, "haxe_owned_post.rb"), "utf8");
for (const expected of [
  "include Decorated",
  "extend Decorated",
  "attr_accessor :title",
  "def display_title()",
]) {
  if (!ownedRuby.includes(expected)) {
    console.error(`Expected Haxe-owned extension output missing: ${expected}`);
    process.exit(1);
  }
}
for (const unexpected of ["def decorated()", "def self.build_label()"]) {
  if (ownedRuby.includes(unexpected)) {
    console.error(`Injected extension stub leaked into generated Ruby: ${unexpected}`);
    process.exit(1);
  }
}

const haxeAuthoredDecoratedRuby = readFileSync(join(outputDir, "haxe_authored_decorated.rb"), "utf8");
for (const expected of [
  "module DecoratedFromHaxe",
  "def haxe_badge(value",
  'return ("haxe-module:" + (value || "null"))',
]) {
  if (!haxeAuthoredDecoratedRuby.includes(expected)) {
    console.error(`Expected Haxe-authored module output missing: ${expected}`);
    process.exit(1);
  }
}
if (haxeAuthoredDecoratedRuby.includes("class DecoratedFromHaxe")) {
  console.error("Haxe-authored module emitted as a Ruby class.");
  process.exit(1);
}

const haxeAuthoredClassMethodsRuby = readFileSync(join(outputDir, "haxe_authored_class_methods.rb"), "utf8");
for (const expected of [
  "module ClassMethodsFromHaxe",
  "def haxe_class_badge(value",
  'return ("haxe-class:" + (value || "null"))',
]) {
  if (!haxeAuthoredClassMethodsRuby.includes(expected)) {
    console.error(`Expected Haxe-authored class-method module output missing: ${expected}`);
    process.exit(1);
  }
}

const haxeModulePostRuby = readFileSync(join(outputDir, "haxe_module_post.rb"), "utf8");
for (const expected of [
  "class HaxeModulePost",
  "include DecoratedFromHaxe",
  "extend ClassMethodsFromHaxe",
]) {
  if (!haxeModulePostRuby.includes(expected)) {
    console.error(`Expected Haxe module receiver output missing: ${expected}`);
    process.exit(1);
  }
}
for (const unexpected of ["def haxe_badge", "def self.haxe_class_badge"]) {
  if (haxeModulePostRuby.includes(unexpected)) {
    console.error(`Injected Haxe-authored module stub leaked into receiver Ruby: ${unexpected}`);
    process.exit(1);
  }
}

const rawBackedRuby = readFileSync(join(outputDir, "haxe_raw_backed_post.rb"), "utf8");
for (const expected of [
  "include RawDecorated",
  "def ruby_class_name()",
  "self.class.name",
]) {
  if (!rawBackedRuby.includes(expected)) {
    console.error(`Expected raw-backed extension output missing: ${expected}`);
    process.exit(1);
  }
}

const mainRuby = readFileSync(join(outputDir, "main.rb"), "utf8");
for (const expected of [
  /LegacyPost\.new/,
  /legacy(?:__hx\d+)?\.slug\(\)/,
  /LegacyPost\.find_by_slug/,
  /owned(?:__hx\d+)?\.decorated\(\)/,
  /HaxeOwnedPost\.build_label/,
  /module_post(?:__hx\d+)?\.haxe_badge\("typed"\)/,
  /HaxeModulePost\.haxe_class_badge\("typed"\)/,
  /raw_backed(?:__hx\d+)?\.raw_decorated\(\)/,
  /"typed patch"\.headline\(\)/,
  /"typed patch"\.surround\("\[", "\]"\)/,
  /"direct patch"\.headline\(\)/,
  /HaxeOnlyLibrary\.headline/,
]) {
  if (!expected.test(mainRuby)) {
    console.error(`Expected extension call shape missing from main.rb: ${expected}`);
    process.exit(1);
  }
}

const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
const expected = [
  "ship-typed-mixins",
  "ship-typed-mixins",
  "decorated:Owned Type",
  "label:abc",
  "title:Owned Type",
  "haxe-module:typed",
  "haxe-class:typed",
  "raw:Raw Island",
  "HaxeRawBackedPost",
  "headline:typed patch",
  "[typed patch]",
  "headline:direct patch",
  "haxe:library",
  "",
].join("\n");

if (actual !== expected) {
  console.error("ruby_extensions stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

expectConflictFailure();
expectPatchContractFailure();
expectPatchOnlyRequireOutput();
expectConcernOutput();
expectPrependRunsBeforeTheClass();
expectImportedContractNames();

function compile(sourceDir, targetDir, options = {}) {
  return run("haxe", [
    "-D",
    `ruby_output=${targetDir}`,
    "-D",
    "reflaxe_runtime",
    ...(options.strictExamples ? ["-D", "reflaxe_ruby_strict_examples"] : []),
    "-cp",
    join(root, "src"),
    "-cp",
    sourceDir,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ], options);
}

// A contract that an import names, also with `as`. The build macro found it and
// added the typed method, but the compiler reads the metadata later, without the
// imports, and left out the `include` line without a message. The Haxe-authored
// module must also load before the class that includes it.
function expectImportedContractNames() {
  const sourceDir = join(root, "test", ".generated", "ruby_extensions_imported_src");
  const targetDir = join(root, "test", ".generated", "ruby_extensions_imported");
  rmSync(sourceDir, { force: true, recursive: true });
  rmSync(targetDir, { force: true, recursive: true });
  mkdirSync(join(sourceDir, "mixins"), { recursive: true });
  writeFileSync(join(sourceDir, "mixins", "Zoned.hx"), [
    "package mixins;",
    '@:rubyModule("Mixins::Zoned")',
    "class Zoned {",
    "\tpublic function zone():String {",
    '\t\treturn "zone";',
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(sourceDir, "Main.hx"), [
    "import mixins.Zoned;",
    "import mixins.Zoned as Renamed;",
    "",
    "@:rubyInclude(Zoned)",
    "class Imported {",
    "\tpublic function new() {}",
    "}",
    "",
    "@:rubyInclude(Renamed)",
    "class Aliased {",
    "\tpublic function new() {}",
    "}",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tSys.println(new Imported().zone() + new Aliased().zone());",
    "\t}",
    "}",
    "",
  ].join("\n"));
  compile(sourceDir, targetDir);
  const output = run("ruby", [join(targetDir, "run.rb")]).stdout;
  if (output !== "zonezone\n") {
    console.error(`Imported extension contracts printed ${JSON.stringify(output)} instead of "zonezone".`);
    process.exit(1);
  }
}

function expectConflictFailure() {
  mkdirSync(failureFixtureDir, { recursive: true });
  writeFileSync(join(failureFixtureDir, "Main.hx"), [
    "@:rubyMixin({module: \"Sluggable\"})",
    "extern interface SluggableInstance {",
    "\tpublic function slug():String;",
    "}",
    "",
    "@:rubyInclude(SluggableInstance)",
    "class DuplicateSlug {",
    "\tpublic function new() {}",
    "\tpublic function slug():String {",
    "\t\treturn \"owned\";",
    "\t}",
    "}",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tSys.println(new DuplicateSlug().slug());",
    "\t}",
    "}",
    "",
  ].join("\n"));

  const result = compile(failureFixtureDir, failureOutputDir, { allowFailure: true });
  if (result.status === 0) {
    console.error("Expected duplicate injected extension method to fail.");
    process.exit(1);
  }
  const output = `${result.stdout}\n${result.stderr}`;
  const expectedDiagnostic = ":rubyInclude cannot inject slug because the target already defines it";
  if (!output.includes(expectedDiagnostic)) {
    console.error(`Missing expected duplicate extension diagnostic: ${expectedDiagnostic}`);
    console.error(output);
    process.exit(1);
  }
}

function expectPatchContractFailure() {
  mkdirSync(patchFailureFixtureDir, { recursive: true });
  writeFileSync(join(patchFailureFixtureDir, "Main.hx"), [
    "@:rubyPatch(String)",
    "extern class BadStringPatch {",
    "\tpublic static function missingReceiver():String;",
    "}",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tSys.println(\"unused\");",
    "\t}",
    "}",
    "",
  ].join("\n"));

  const result = compile(patchFailureFixtureDir, patchFailureOutputDir, { allowFailure: true });
  if (result.status === 0) {
    console.error("Expected malformed @:rubyPatch contract to fail.");
    process.exit(1);
  }
  const output = `${result.stdout}\n${result.stderr}`;
  const expectedDiagnostic = "@:rubyPatch contract method missingReceiver must declare the patched receiver as its first argument";
  if (!output.includes(expectedDiagnostic)) {
    console.error(`Missing expected ruby patch diagnostic: ${expectedDiagnostic}`);
    console.error(output);
    process.exit(1);
  }
}

function expectPatchOnlyRequireOutput() {
  mkdirSync(patchOnlyFixtureDir, { recursive: true });
  writeFileSync(join(patchOnlyFixtureDir, "ActiveSupportStringPatch.hx"), [
    "@:rubyRequire(\"active_support/core_ext/object/blank\")",
    "@:rubyPatch(String)",
    "extern class ActiveSupportStringPatch {",
    "\t@:native(\"blank?\")",
    "\tpublic static function blank(receiver:String):Bool;",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(patchOnlyFixtureDir, "Main.hx"), [
    "using ActiveSupportStringPatch;",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tSys.println(\"\".blank());",
    "\t}",
    "}",
    "",
  ].join("\n"));

  compile(patchOnlyFixtureDir, patchOnlyOutputDir);
  const runRuby = readFileSync(join(patchOnlyOutputDir, "hx_loader.rb"), "utf8");
  if (!runRuby.includes('require "active_support/core_ext/object/blank"')) {
    console.error("Expected patch-only @:rubyRequire metadata to be emitted in hx_loader.rb.");
    console.error(runRuby);
    process.exit(1);
  }
  const mainRuby = readFileSync(join(patchOnlyOutputDir, "main.rb"), "utf8");
  if (!mainRuby.includes('puts(HXRuby.stringify("".blank?()))')) {
    console.error("Expected patch-only call to lower to direct receiver dispatch.");
    console.error(mainRuby);
    process.exit(1);
  }
}

function expectConcernOutput() {
  mkdirSync(concernFixtureDir, { recursive: true });
  writeFileSync(join(concernFixtureDir, "Main.hx"), [
    "@:rubyConcern(\"Trackable\")",
    "class Trackable {",
    "\tpublic function trackingLabel():String {",
    "\t\treturn \"tracked\";",
    "\t}",
    "",
    "\tpublic static function lookupLabel(value:String):String {",
    "\t\treturn \"lookup:\" + value;",
    "\t}",
    "}",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tvar concern:Class<Trackable> = Trackable;",
    "\t\tSys.println(concern != null);",
    "\t}",
    "}",
    "",
  ].join("\n"));

  compile(concernFixtureDir, concernOutputDir);
  const concernRuby = readFileSync(join(concernOutputDir, "trackable.rb"), "utf8");
  for (const expected of [
    'require "active_support/concern"',
    "module Trackable",
    "extend ActiveSupport::Concern",
    "def tracking_label()",
    "class_methods do",
    "def lookup_label(value",
  ]) {
    if (!concernRuby.includes(expected)) {
      console.error(`Expected Haxe-authored concern output missing: ${expected}`);
      console.error(concernRuby);
      process.exit(1);
    }
  }
  if (concernRuby.includes("class Trackable")) {
    console.error("Haxe-authored concern emitted as a Ruby class.");
    process.exit(1);
  }
}

// `prepend` puts the Ruby module before the class in the method lookup, so the
// module method runs first and reaches the Haxe method through `super`. With
// `include` the program would print only "saved".
function expectPrependRunsBeforeTheClass() {
  const sourceDir = join(root, "test", ".generated", "ruby_extensions_prepend_src");
  const targetDir = join(root, "test", ".generated", "ruby_extensions_prepend");
  for (const directory of [sourceDir, targetDir]) rmSync(directory, { force: true, recursive: true });
  mkdirSync(sourceDir, { recursive: true });
  writeFileSync(join(sourceDir, "Main.hx"), [
    "@:rubyMixin({module: \"InstrumentedSave\"})",
    "extern interface InstrumentedSaveInstance {",
    "\tpublic function save():String;",
    "\tpublic function saveCount():Int;",
    "}",
    "",
    "@:rubyRequireRelative(\"./support/instrumented_save\")",
    "@:rubyPrepend(InstrumentedSaveInstance)",
    "class Invoice {",
    "\tpublic function new() {}",
    "",
    "\t// The Ruby module wraps this method.",
    "\t@:rubyExtensionOverride",
    "\tpublic function save():String {",
    "\t\treturn \"saved\";",
    "\t}",
    "}",
    "",
    "class Main {",
    "\tstatic function main():Void {",
    "\t\tvar invoice = new Invoice();",
    "\t\tSys.println(invoice.save());",
    "\t\tSys.println(invoice.saveCount());",
    "\t}",
    "}",
    "",
  ].join("\n"));
  compile(sourceDir, targetDir);
  mkdirSync(join(targetDir, "support"), { recursive: true });
  writeFileSync(join(targetDir, "support", "instrumented_save.rb"), [
    "module InstrumentedSave",
    "  def save",
    "    @save_count = save_count + 1",
    "    \"before, #{super}, after\"",
    "  end",
    "",
    "  def save_count = @save_count || 0",
    "end",
    "",
  ].join("\n"));

  const invoiceRuby = readFileSync(join(targetDir, "invoice.rb"), "utf8");
  if (!invoiceRuby.includes("prepend InstrumentedSave") || invoiceRuby.includes("def save_count")) {
    console.error("Expected `prepend InstrumentedSave` and no stub of a contract method in invoice.rb.");
    console.error(invoiceRuby);
    process.exit(1);
  }
  const printed = run("ruby", [join(targetDir, "run.rb")]).stdout;
  if (printed !== "before, saved, after\n1\n") {
    console.error(`@:rubyPrepend must run the module method first, got ${JSON.stringify(printed)}`);
    process.exit(1);
  }
}

function assertOrdered(haystack, needles) {
  let lastIndex = -1;
  for (const needle of needles) {
    const index = haystack.indexOf(needle);
    if (index === -1) {
      console.error(`Missing expected line: ${needle}`);
      process.exit(1);
    }
    if (index <= lastIndex) {
      console.error(`Line out of order: ${needle}`);
      process.exit(1);
    }
    lastIndex = index;
  }
}

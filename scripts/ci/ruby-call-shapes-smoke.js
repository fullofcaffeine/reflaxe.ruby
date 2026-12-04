#!/usr/bin/env node

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "ruby_call_shapes");
// Runtime fixture for the implicit String <-> ruby.Symbol conversions (haxe_ruby-jlqg.71).
// It lives outside the example so the example stays a short teaching file.
const implicitSymbolFixtureDir = join(root, "test", "fixtures", "ruby_call_shapes", "implicit_symbol");
const implicitSymbolOutputDir = join(root, "test", ".generated", "ruby_call_shapes_implicit_symbol");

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

rmSync(outputDir, { force: true, recursive: true });

if (!compileWithFirstAvailableReflaxe(join(root, "examples", "ruby_call_shapes"), outputDir)) {
  console.error("Unable to compile ruby_call_shapes through Reflaxe.");
  process.exit(1);
}

for (const file of ["hxruby/core.rb", "main.rb", "run.rb"]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    console.error(`Expected generated Ruby file missing: ${fullPath}`);
    process.exit(1);
  }
}

const supportDir = join(outputDir, "support");
mkdirSync(supportDir, { recursive: true });
writeFileSync(join(supportDir, "native_interop.rb"), [
  "module NativeInterop",
  "  def self.describe(name:, count:)",
  "    \"#{name}:#{count}\"",
  "  end",
  "",
  "  def self.each(values)",
  "    values.each { |value| yield value }",
  "  end",
  "",
  "  def self.describe_optional(name:, count:, **options)",
  "    unknown = options.keys - [:label_text]",
  "    raise ArgumentError, \"unknown keyword: #{unknown.inspect}\" unless unknown.empty?",
  "    label = options.key?(:label_text) ? options[:label_text].inspect : 'missing'",
  "    \"#{name}:#{count}:#{label}\"",
  "  end",
  "",
  "  def self.describe_details(name:, tags:, count:)",
  "    \"#{name}:#{count}:#{tags.join('|')}\"",
  "  end",
  "",
  "  def self.with_options(values, prefix:, tags:, count:)",
  "    values.each { |value| yield value }",
  "  end",
  "",
  "  def self.accept_symbol(value)",
  "    value.is_a?(Symbol) ? value.to_s : \"not-symbol\"",
  "  end",
  "end",
  "",
].join("\n"));

const mainRuby = readFileSync(join(outputDir, "main.rb"), "utf8");
for (const expected of [
  /NativeInterop\.describe\(name: "ruby", count: 2\)/,
  /NativeInterop\.describe_optional\(name: "inline", count: 3\)/,
  /NativeInterop\.describe_optional\(count: stored\["count"\], name: stored\["name"\], \*\*\(stored\.key\?\("label"\) \? \{label_text: stored\["label"\]\} : \{\}\)\)/,
  /describe_value(?:__hx\d+)? = ->\(\*haxe_args(?:__hx\d+)?\) do/,
  /NativeInterop\.describe_optional\(count: keyword_options(?:__hx\d+)?\["count"\], name: keyword_options(?:__hx\d+)?\["name"\]/,
  /NativeInterop\.describe_details\(name: "ruby", tags: \[:fast, :typed\], count: count(?:__hx\d+)?\)/,
  /NativeInterop\.each\(\[1, 2\]\) \{ \|value(?:__hx\d+)?\| puts\(HXRuby\.stringify\(value(?:__hx\d+)?\)\) \}/,
  /NativeInterop\.each\(\*haxe_args(?:__hx\d+)?, &callable_block(?:__hx\d+)?\)/,
  /NativeInterop\.with_options\(\[3, 4\], prefix: "item", tags: \[:safe\], count: count(?:__hx\d+)?\) do \|value(?:__hx\d+)?\|/,
  /Kernel\.print\("item="\)/,
  /NativeInterop\.accept_symbol\(:ready\)/,
  /NativeInterop\.accept_symbol\(:"\\#\{literal\}"\)/,
  /dynamic_symbol_name(?:__hx\d+)? = "dynamic"/,
  /NativeInterop\.accept_symbol\(dynamic_symbol_name(?:__hx\d+)?\.to_sym\(\)\)/,
  /Kernel\.puts\("kernel"\)/,
]) {
  if (!expected.test(mainRuby)) {
    console.error(`Expected call shape missing from main.rb: ${expected}`);
    process.exit(1);
  }
}

const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
const expected = readFileSync(join(root, "test", "fixtures", "ruby_call_shapes", "expected.stdout"), "utf8");

if (actual !== expected) {
  console.error("ruby_call_shapes stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

checkImplicitSymbolConversions();

// Generated shape and runtime result must both hold: the shape shows the direct
// Ruby lowering (no helper call), and the Ruby run shows which class arrived.
function checkImplicitSymbolConversions() {
  rmSync(implicitSymbolOutputDir, { force: true, recursive: true });
  if (!compileWithFirstAvailableReflaxe(implicitSymbolFixtureDir, implicitSymbolOutputDir)) {
    console.error("Unable to compile the ruby_call_shapes implicit_symbol fixture through Reflaxe.");
    process.exit(1);
  }

  const fixtureSupportDir = join(implicitSymbolOutputDir, "support");
  mkdirSync(fixtureSupportDir, { recursive: true });
  writeFileSync(join(fixtureSupportDir, "symbol_probe.rb"), [
    "module SymbolProbe",
    "  def self.kind(value)",
    "    \"#{value.class}:#{value}\"",
    "  end",
    "",
    "  def self.tags(tags:)",
    "    tags.map { |tag| kind(tag) }.join('|')",
    "  end",
    "",
    "  def self.string_kind(value)",
    "    kind(value)",
    "  end",
    "end",
    "",
  ].join("\n"));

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
      console.error(`Expected implicit symbol shape missing from implicit_symbol main.rb: ${expectedShape}`);
      process.exit(1);
    }
  }
  for (const forbiddenShape of [/SymbolProbe\.kind\("/, /SymbolImpl\.to_string/]) {
    if (forbiddenShape.test(fixtureRuby)) {
      console.error(`Unconverted Symbol shape found in implicit_symbol main.rb: ${forbiddenShape}`);
      process.exit(1);
    }
  }

  const fixtureActual = run("ruby", [join(implicitSymbolOutputDir, "run.rb")]).stdout;
  const fixtureExpected = readFileSync(join(implicitSymbolFixtureDir, "expected.stdout"), "utf8");
  if (fixtureActual !== fixtureExpected) {
    console.error("ruby_call_shapes implicit_symbol stdout mismatch");
    console.error(`expected: ${JSON.stringify(fixtureExpected)}`);
    console.error(`actual:   ${JSON.stringify(fixtureActual)}`);
    process.exit(1);
  }
}

function compileWithFirstAvailableReflaxe(classPath, targetDir) {
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    const result = run("haxe", [
      "-D",
      `ruby_output=${targetDir}`,
      "-D",
      "reflaxe_runtime",
      "-cp",
      join(root, "src"),
      "-cp",
      classPath,
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      "Main",
    ], { allowFailure: true });
    if (result.status === 0) {
      return result;
    }
    reportHaxeFailure(result);
  }
  return null;
}

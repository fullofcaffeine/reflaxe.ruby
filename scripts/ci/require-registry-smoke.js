#!/usr/bin/env node

// Owner of test/fixtures/require_registry (formerly examples/require_metadata).
//
// The snapshot case `require_registry` owns the exact generated text. This
// smoke checks what a snapshot cannot: extern classes emit no Ruby file, the
// `require` lines come out sorted and de-duplicated in both the loader and the
// type shell, and the program runs. The committed Ruby side (support/*.rb)
// uses `JSON` and `Date` without requiring them, so the run fails unless the
// generated require lines load first.

const { cpSync, existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "fixtures", "require_registry");
const outputDir = join(root, "test", ".generated", "require_registry");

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

if (!compileWithFirstAvailableReflaxe()) {
  fail("Unable to compile test/fixtures/require_registry through Reflaxe.");
}

for (const file of ["main.rb", "run.rb"]) {
  if (!existsSync(join(outputDir, file))) {
    fail(`Expected generated Ruby file missing: ${join(outputDir, file)}`);
  }
}

for (const file of ["json_keys.rb", "calendar.rb"]) {
  if (existsSync(join(outputDir, file))) {
    fail(`Extern should not be emitted: ${file}`);
  }
}

const loaderRuby = readFileSync(join(outputDir, "hx_loader.rb"), "utf8");
assertOrdered(loaderRuby, [
  "$LOAD_PATH.unshift(__dir__)",
  'require "date"',
  'require "json"',
  'require "set"',
  'require_relative "./support/calendar"',
  'require_relative "./support/json_keys"',
  'require_relative "hxruby/core"',
  'require_relative "main"',
]);

const mainRuby = readFileSync(join(outputDir, "main.rb"), "utf8");
assertOrdered(mainRuby, [
  'require "date"',
  'require "json"',
  'require "set"',
  'require_relative "./support/calendar"',
  'require_relative "./support/json_keys"',
]);

if (count(loaderRuby, 'require "json"') !== 1 || count(mainRuby, 'require "json"') !== 1) {
  fail("Duplicate require metadata was not deduplicated.");
}

cpSync(join(fixtureDir, "support"), join(outputDir, "support"), { recursive: true });
const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
const expected = readFileSync(join(fixtureDir, "expected.stdout"), "utf8");
if (actual !== expected) {
  console.error("require_registry stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

console.log("[require-registry] OK (sorted, de-duplicated require lines; the program ran)");

function compileWithFirstAvailableReflaxe() {
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    const result = run("haxe", [
      "-D",
      `ruby_output=${outputDir}`,
      "-D",
      "reflaxe_runtime",
      "-cp",
      join(root, "src"),
      "-cp",
      fixtureDir,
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

function assertOrdered(haystack, needles) {
  let lastIndex = -1;
  for (const needle of needles) {
    const index = haystack.indexOf(needle);
    if (index === -1) {
      fail(`Missing expected line: ${needle}`);
    }
    if (index <= lastIndex) {
      fail(`Require line out of order: ${needle}`);
    }
    lastIndex = index;
  }
}

function count(haystack, needle) {
  return haystack.split(needle).length - 1;
}

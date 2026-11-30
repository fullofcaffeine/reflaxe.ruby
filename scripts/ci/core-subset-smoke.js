#!/usr/bin/env node

const { existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "core_subset");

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

if (!compileWithFirstAvailableReflaxe()) {
  console.error("Unable to compile core_subset through Reflaxe.");
  process.exit(1);
}

const mainRuby = join(outputDir, "main.rb");
if (!existsSync(mainRuby)) {
  console.error(`Expected generated Ruby entrypoint missing: ${mainRuby}`);
  process.exit(1);
}

const actual = run("ruby", [mainRuby]).stdout;
const expected = readFileSync(join(root, "test", "fixtures", "core_subset", "expected.stdout"), "utf8");
const accepted = new Set([
  expected,
  // Ruby 4.0 formats Hash#inspect with spaces around hash rockets. The compiler
  // contract here is that Haxe anonymous structures lower to a Ruby Hash, not the
  // exact VM-owned inspect whitespace.
  expected.replace('{"name"=>"ruby", "count"=>3}', '{"name" => "ruby", "count" => 3}'),
]);

if (!accepted.has(actual)) {
  console.error("core_subset stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

runCoreSemanticsDifferential();

// Wrong-code regressions (test/core_semantics): a snapshot can pin a shape that
// is wrong, so this lane checks behavior. The Haxe interpreter is the oracle;
// the committed expected.stdout must match it, and so must the generated Ruby
// in both profiles.
function runCoreSemanticsDifferential() {
  const sourceRoot = join(root, "test", "core_semantics", "src_haxe");
  const expectedSemantics = readFileSync(join(root, "test", "core_semantics", "expected.stdout"), "utf8");
  const oracle = spawnSync("haxe", ["-main", "Main", "--interp"], { cwd: sourceRoot, encoding: "utf8" });
  if (oracle.status !== 0) {
    process.stderr.write(oracle.stdout + oracle.stderr);
    process.exit(oracle.status ?? 1);
  }
  assertSameLines("core_semantics haxe --interp oracle", expectedSemantics, oracle.stdout);

  const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
  for (const profile of ["ruby_first", "portable"]) {
    const semanticsOutputDir = join(root, "test", ".generated", "core_semantics", profile);
    rmSync(semanticsOutputDir, { force: true, recursive: true });
    run("haxe", [
      "-D",
      `ruby_output=${semanticsOutputDir}`,
      "-D",
      "reflaxe_runtime",
      "-D",
      `reflaxe_ruby_profile=${profile}`,
      "-cp",
      join(root, "src"),
      "-cp",
      sourceRoot,
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      "Main",
    ]);
    const ruby = run("ruby", [join(semanticsOutputDir, "run.rb")]).stdout;
    assertSameLines(`core_semantics Ruby (${profile})`, expectedSemantics, ruby);
  }
}

function assertSameLines(label, expectedText, actualText) {
  if (actualText === expectedText) return;
  const expectedLines = expectedText.split("\n");
  const actualLines = actualText.split("\n");
  console.error(`${label} stdout mismatch`);
  for (let index = 0; index < Math.max(expectedLines.length, actualLines.length); index++) {
    if (expectedLines[index] !== actualLines[index]) {
      console.error(`line ${index + 1} expected: ${JSON.stringify(expectedLines[index])}`);
      console.error(`line ${index + 1} actual:   ${JSON.stringify(actualLines[index])}`);
    }
  }
  process.exit(1);
}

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
      join(root, "examples", "core_subset"),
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

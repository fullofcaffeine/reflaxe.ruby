#!/usr/bin/env node

const { existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { checkTourOracles, compileAndRun } = require("./lib/tour-example");

// This lane owns two programs:
// - examples/exception_flow, the language-tour example (typed `FlowError`);
// - test/fixtures/exception_flow_regressions, the catch-order, native-error
//   and rethrow cases that were part of the example before it became a tour
//   entry. The generated-shape and uncaught-backtrace checks below read the
//   regression program, because that is where those shapes are emitted.
const root = resolve(__dirname, "..", "..");
const exampleOutputDir = join(root, "test", ".generated", "exception_flow");
const outputDir = join(root, "test", ".generated", "exception_flow_regressions");
const regressionsRoot = join(root, "test", "fixtures", "exception_flow_regressions");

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

compileAndCheckStdout("exception_flow", join(root, "examples", "exception_flow"), exampleOutputDir, join(root, "test", "fixtures", "exception_flow", "expected.stdout"), [
  "flow_error.rb",
  "hxruby/core.rb",
  "hxruby/hx_exception.rb",
  "main.rb",
  "run.rb",
]);
// The typed error is an ordinary Ruby error class, raised and rescued by name.
const exampleSource = readFileSync(join(exampleOutputDir, "main.rb"), "utf8");
for (const expectedShape of ["raise FlowError.new(", "rescue FlowError => "]) {
  if (!exampleSource.includes(expectedShape)) {
    console.error(`exception_flow missing structural shape: ${expectedShape}`);
    process.exit(1);
  }
}
// The example depends on Ruby behavior (a native JSON parse error), so it has
// no interpreter result; the `portable` profile must still print the same.
checkTourOracles("exception_flow", { interp: false, profiles: ["portable"] });

const expectedRegressions = join(regressionsRoot, "expected.stdout");
compileAndCheckStdout("exception_flow_regressions", join(regressionsRoot, "src_haxe"), outputDir, expectedRegressions, ["hxruby/core.rb", "hxruby/hx_exception.rb", "main.rb", "run.rb"]);
compileAndRun(
  "exception_flow_regressions Ruby (portable)",
  join(regressionsRoot, "src_haxe"),
  join(root, "test", ".generated", "exception_flow_regressions_profiles", "portable"),
  "portable",
  readFileSync(expectedRegressions, "utf8"),
);

const generatedSource = readFileSync(join(outputDir, "main.rb"), "utf8");
for (const expectedShape of [
  "rescue StandardError => haxe_exception",
  "HxException.caught(haxe_exception)",
  "HXRuby.is_of_type(haxe_thrown, String)",
  "HXRuby.is_of_type(haxe_thrown, Int)",
  "HXRuby.is_of_type(haxe_thrown, StandardError)",
  "raise HxException.wrap(",
]) {
  if (!generatedSource.includes(expectedShape)) {
    console.error(`exception_flow_regressions missing structural shape: ${expectedShape}`);
    process.exit(1);
  }
}
if (generatedSource.includes("HxException.new(") || exampleSource.includes("HxException.new(") || !/else\n\s+raise\n/.test(generatedSource)) {
  console.error("exception_flow_regressions must wrap through HxException.wrap and bare-reraise unmatched catches");
  process.exit(1);
}
if ((generatedSource.match(/HxException\.wrap\(Main\.next_thrown_value\(\)\)/g) ?? []).length !== 1) {
  console.error("exception_flow_regressions thrown expression must be emitted exactly once");
  process.exit(1);
}

const uncaught = run("ruby", [
  `-I${outputDir}`,
  "-e",
  'require "hxruby/core"; require "hxruby/hx_exception"; require "main"; Main.fail',
], { allowFailure: true });
const uncaughtOutput = `${uncaught.stdout}\n${uncaught.stderr}`;
const generatedMain = join(outputDir, "main.rb");
if (uncaught.status === 0 || !uncaughtOutput.includes(`${generatedMain}:`) || !uncaughtOutput.includes("HxValueException") || !uncaughtOutput.includes("boom")) {
  process.stdout.write(uncaught.stdout);
  process.stderr.write(uncaught.stderr);
  console.error("Uncaught Haxe exception did not retain a useful generated-Ruby backtrace.");
  process.exit(1);
}

function compileAndCheckStdout(label, sourceDir, targetDir, expectedPath, requiredFiles) {
  rmSync(targetDir, { force: true, recursive: true });
  if (!compileWithFirstAvailableReflaxe(sourceDir, targetDir)) {
    console.error(`Unable to compile ${label} through Reflaxe.`);
    process.exit(1);
  }
  for (const file of requiredFiles) {
    const fullPath = join(targetDir, file);
    if (!existsSync(fullPath)) {
      console.error(`Expected generated Ruby file missing: ${fullPath}`);
      process.exit(1);
    }
  }
  const actual = run("ruby", [join(targetDir, "run.rb")]).stdout;
  const expected = readFileSync(expectedPath, "utf8");
  if (actual !== expected) {
    console.error(`${label} stdout mismatch`);
    console.error(`expected: ${JSON.stringify(expected)}`);
    console.error(`actual:   ${JSON.stringify(actual)}`);
    process.exit(1);
  }
}

function compileWithFirstAvailableReflaxe(sourceDir, targetDir) {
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
      sourceDir,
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

// Shared checks for the language-tour examples (examples/README.md).
//
// Why this module exists: each tour smoke compiled its example once, under the
// default `ruby_first` profile, and compared stdout with a committed file. That
// does not show that the committed file is what Haxe itself prints, or that
// the `portable` profile prints the same. `checkTourOracles` adds both checks:
// - the Haxe interpreter (`haxe --interp`) must print the committed stdout,
//   for examples that do not depend on Ruby behavior;
// - the generated Ruby must print it under `ruby_first` and under `portable`.
//
// Contract: every function stops the process with a non-zero status and a
// message that names the example on the first mismatch. Output goes under
// test/.generated/<name>_profiles/<profile> so that it does not replace the
// directory the calling smoke inspects.

const { existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded, vendoredReflaxeSrc } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");
const profiles = Object.freeze(["ruby_first", "portable"]);

function fail(message, result) {
  if (result) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
  }
  console.error(message);
  process.exit(1);
}

// Arguments for one Reflaxe compile of `sourceDir` (absolute) into `outputDir`.
function compileArgs(sourceDir, outputDir, profile) {
  return [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
    ...(profile ? ["-D", `reflaxe_ruby_profile=${profile}`] : []),
    "-cp",
    join(root, "src"),
    "-cp",
    sourceDir,
    "-cp",
    vendoredReflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ];
}

// Compiles `sourceDir` and returns the spawn result. The caller decides what a
// failure means, so a negative test can use the same compile.
function compile(sourceDir, outputDir, profile) {
  rmSync(outputDir, { force: true, recursive: true });
  return spawnSyncBounded("haxe", compileArgs(sourceDir, outputDir, profile), {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
}

function assertStdout(label, expected, actual) {
  if (actual === expected) return;
  console.error(`${label} stdout mismatch`);
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

// Compiles and runs `sourceDir` under one profile and compares stdout.
// Returns the output directory.
function compileAndRun(label, sourceDir, outputDir, profile, expected) {
  const compiled = compile(sourceDir, outputDir, profile);
  if (compiled.status !== 0) fail(`Unable to compile ${label} through Reflaxe.`, compiled);
  const runRuby = join(outputDir, "run.rb");
  if (!existsSync(runRuby)) fail(`Expected generated Ruby runner missing: ${runRuby}`);
  const ruby = spawnSyncBounded("ruby", [runRuby], { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  if (ruby.status !== 0) fail(`${label} generated Ruby exited with status ${ruby.status}.`, ruby);
  assertStdout(label, expected, ruby.stdout);
  return outputDir;
}

// options.interp: false for an example that depends on Ruby behavior and so
// has no interpreter result. options.interpClassPaths: extra class paths the
// interpreter needs (the Reflaxe compile adds `std` itself). options.profiles:
// the profiles to compile; a smoke that has already compiled and run the
// default `ruby_first` output passes `["portable"]`.
function checkTourOracles(name, options = {}) {
  const sourceDir = join(root, "examples", name);
  const expected = readFileSync(join(root, "test", "fixtures", name, "expected.stdout"), "utf8");
  if (options.interp !== false) {
    const classPaths = (options.interpClassPaths ?? []).flatMap((path) => ["-cp", join(root, path)]);
    const oracle = spawnSyncBounded("haxe", [...classPaths, "-main", "Main", "--interp"], {
      cwd: sourceDir,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    if (oracle.status !== 0) fail(`${name} did not run on the Haxe interpreter.`, oracle);
    assertStdout(`${name} haxe --interp oracle`, expected, oracle.stdout);
  }
  for (const profile of options.profiles ?? profiles) {
    compileAndRun(`${name} Ruby (${profile})`, sourceDir, join(root, "test", ".generated", `${name}_profiles`, profile), profile, expected);
  }
}

module.exports = { assertStdout, checkTourOracles, compile, compileAndRun, fail, profiles };

#!/usr/bin/env node

const { existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { checkTourOracles } = require("./lib/tour-example");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "hello_world");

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

const compileResult = compileWithFirstAvailableReflaxe();
if (!compileResult) {
  console.error("Unable to compile hello_world through Reflaxe.");
  console.error("Checked vendored Reflaxe candidates:");
  for (const path of reflaxeCandidates) {
    console.error(`  - ${path}`);
  }
  process.exit(1);
}

const mainRuby = join(outputDir, "main.rb");
if (!existsSync(mainRuby)) {
  console.error(`Expected generated Ruby entrypoint missing: ${mainRuby}`);
  process.exit(1);
}

const actual = run("ruby", [mainRuby]).stdout;
const expected = readFileSync(join(root, "test", "fixtures", "hello_world", "expected.stdout"), "utf8");

if (actual !== expected) {
  console.error("hello_world stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

// The committed stdout must also be what the Haxe interpreter prints and what
// the `portable` profile prints (the run above used the default `ruby_first`).
checkTourOracles("hello_world", { interpClassPaths: ["std"], profiles: ["portable"] });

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
      join(root, "examples", "hello_world"),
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

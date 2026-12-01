#!/usr/bin/env node

// Differential runtime contract (see test/runtime_parity/README.md).
//
// Why this is not a snapshot: the contract is behavior, not generated shape.
// The same Haxe program runs on the Haxe interpreter (the oracle) and as Ruby
// compiled with each public profile; all outputs must equal the committed
// expected.stdout. The committed file makes a change of the oracle visible in
// review instead of silently moving the target.

const { existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "runtime_parity");
const sourceDir = join(fixtureDir, "src_haxe");
const expected = readFileSync(join(fixtureDir, "expected.stdout"), "utf8");
const reflaxeCandidates = [
  join(root, "vendor", "reflaxe", "src"),
  resolve(root, "..", "haxe.elixir.codex", "vendor", "reflaxe", "src"),
  resolve(root, "..", "wt-c07bfa5c", "vendor", "reflaxe", "src"),
  resolve(root, "..", "haxe.rust", "vendor", "reflaxe", "src"),
];

function run(command, args, cwd) {
  return spawnSync(command, args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

function fail(message, result) {
  console.error(`[runtime-parity] ${message}`);
  if (result) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
  }
  process.exit(1);
}

function assertExpected(label, actual) {
  if (actual === expected) {
    return;
  }
  const expectedLines = expected.split("\n");
  const actualLines = actual.split("\n");
  const index = expectedLines.findIndex((line, lineIndex) => line !== actualLines[lineIndex]);
  const line = index === -1 ? expectedLines.length : index;
  console.error(`[runtime-parity] ${label} output differs from test/runtime_parity/expected.stdout at line ${line + 1}`);
  console.error(`  expected: ${JSON.stringify(expectedLines[line])}`);
  console.error(`  actual:   ${JSON.stringify(actualLines[line])}`);
  process.exit(1);
}

// The interpreter runs from inside the fixture directory: `--interp` with a
// `-cp` that points elsewhere has printed nothing in this repository before.
const oracle = run("haxe", ["-main", "Main", "--interp"], sourceDir);
if (oracle.status !== 0) {
  fail("the Haxe interpreter oracle failed", oracle);
}
assertExpected("Haxe interpreter (oracle)", oracle.stdout);

for (const profile of ["ruby_first", "portable"]) {
  const outputDir = join(root, "test", ".generated", "runtime_parity", profile);
  rmSync(outputDir, { force: true, recursive: true });
  let compiled = null;
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) continue;
    compiled = run("haxe", [
      "-D",
      `ruby_output=${outputDir}`,
      "-D",
      `reflaxe_ruby_profile=${profile}`,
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
    ], root);
    if (compiled.status === 0) break;
  }
  if (!compiled || compiled.status !== 0) {
    fail(`unable to compile the fixture with profile ${profile}`, compiled);
  }
  const ruby = run("ruby", [join(outputDir, "run.rb")], root);
  if (ruby.status !== 0) {
    fail(`generated Ruby failed with profile ${profile}`, ruby);
  }
  assertExpected(`Ruby (${profile})`, ruby.stdout);
}

console.log("[runtime-parity] interpreter, ruby_first and portable outputs match expected.stdout");

#!/usr/bin/env node

// Scaling contract for the generated-code runtime (see
// test/runtime_scaling/README.md). Generated shape cannot show whether a
// character loop or a StringBuf loop is linear, so this lane compiles real
// loops and lets test/runtime_scaling/scaling_check.rb compare their growth
// between two input sizes. It asserts ratios, never absolute times.

const { existsSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "runtime_scaling");
const outputDir = join(root, "test", ".generated", "runtime_scaling");
const reflaxeCandidates = [
  join(root, "vendor", "reflaxe", "src"),
  resolve(root, "..", "haxe.elixir.codex", "vendor", "reflaxe", "src"),
  resolve(root, "..", "wt-c07bfa5c", "vendor", "reflaxe", "src"),
  resolve(root, "..", "haxe.rust", "vendor", "reflaxe", "src"),
];

rmSync(outputDir, { force: true, recursive: true });

let compiled = null;
for (const reflaxeSrc of reflaxeCandidates) {
  if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) continue;
  compiled = spawnSync("haxe", [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
    "-cp",
    join(root, "src"),
    "-cp",
    join(fixtureDir, "src_haxe"),
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ], { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  if (compiled.status === 0) break;
}
if (!compiled || compiled.status !== 0) {
  console.error("[runtime-scaling] unable to compile the scaling fixture through Reflaxe.");
  if (compiled) {
    process.stdout.write(compiled.stdout);
    process.stderr.write(compiled.stderr);
  }
  process.exit(1);
}

const check = spawnSync("ruby", [join(fixtureDir, "scaling_check.rb"), outputDir], {
  cwd: root,
  encoding: "utf8",
  stdio: ["ignore", "inherit", "inherit"],
});
process.exit(check.status ?? 1);

#!/usr/bin/env node

"use strict";

/**
 * The amount of work of a compile, run by `npm run test:stage-times`.
 *
 * Why: a rule or a pass that is added to the compiler can cost more than it
 * looks, and a time limit on a shared machine cannot show it. This check counts
 * instead. The same compile gives the same counts on a busy and on an idle
 * machine: the walks to the last call, the memory to less than 0.1 percent.
 *
 * It compiles the todoapp with 2, 5 and 8 copies of its board
 * (`scripts/benchmark/larger-app.js`) and reads two counts:
 * - words: the memory that Haxe allocated, from the OCaml runtime. A
 *   declaration or a body that is read again (`Ref.get()`,
 *   `ClassField.expr()`) is encoded again, and that is mostly allocation.
 * - walks: the calls of `TypedExprTools.iter`, one for each typed expression
 *   that a pass visits.
 *
 * It fails when:
 * - one copy costs more words or walks for each lowered expression than the
 *   limit below. When the todoapp grows, both sides grow.
 * - the last three copies cost clearly more than the three before them: some
 *   work then grows with the square of the app.
 * - the app needs a deep call stack. Haxe allows 1000 calls by default. A
 *   build macro that makes Haxe build the next class inside its own call uses
 *   that up in an app with many views.
 * - a second compile without a change writes a file.
 *
 * To raise a limit, first find the new cost with "Profiling a Slow Compile" in
 * docs/performance.md, and say in the change why the app needs it.
 */

const { mkdirSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded, vendoredReflaxeSrc } = require("./lib/haxe-compile");
const { rubyCompilerArgs } = require("../benchmark/compile-workloads");
const { writeLargerApp } = require("../benchmark/larger-app");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

// 2026-12-24: 120,000 words and 45 walks. The limits leave room for a few new passes.
const MAX_WORDS = 145_000;
const MAX_WALKS = 54;
const MAX_GROWTH = 1.12;
const CALL_DEPTH = 400;
const SIZES = [2, 5, 8];

const work = join(resolve(__dirname, "..", ".."), "test", ".generated", `compile_work-${process.pid}`);
process.on("exit", () => rmSync(work, { force: true, recursive: true }));

const counts = SIZES.map((copies) => {
  const source = join(work, `app-${copies}`);
  mkdirSync(source, { recursive: true });
  writeLargerApp(source, copies);
  const stages = join(work, `stages-${copies}.json`);
  const output = join(work, `out-${copies}`);
  const workload = { source, rails: true, extra: todoappSourcesArgs(source) };
  const compile = (...extra) => {
    const args = rubyCompilerArgs(output, workload, vendoredReflaxeSrc, [`eval-call-stack-depth=${CALL_DEPTH}`, `reflaxe_ruby_stage_times=${stages}`]);
    const result = spawnSyncBounded("haxe", [...args, ...extra], { encoding: "utf8", maxBuffer: 64 * 1024 * 1024, env: { ...process.env, OCAMLRUNPARAM: "v=0x400" } });
    const text = `${result.stdout}${result.stderr}`;
    if (result.status !== 0) fail(`${copies} copies do not compile with ${CALL_DEPTH} nested calls:\n${text.split("\n").slice(0, 40).join("\n")}`);
    return text;
  };
  const words = number(compile(), /allocated_words: (\d+)/, "allocated words");
  const again = compile("--times", "-D", "eval-times");
  if (!again.includes("No files updated.")) fail(`${copies} copies: a second compile without a change wrote a file`);
  const walks = number(again, /^\s*iter\s*\|[^\n]*\|\s*(\d+) \| haxe\.macro\.TypedExprTools\s*$/m, "walks");
  const lowered = JSON.parse(readFileSync(stages, "utf8")).counters.expressionsLowered;
  console.log(`[compile-work] ${copies} copies: ${words} words, ${walks} walks, ${lowered} expressions lowered`);
  return { words, walks, lowered };
});

const [first, second] = [1, 2].map((index) => Object.fromEntries(["words", "walks"].map((name) =>
  [name, (counts[index][name] - counts[index - 1][name]) / (counts[index].lowered - counts[index - 1].lowered)])));
for (const [name, limit] of [["words", MAX_WORDS], ["walks", MAX_WALKS]]) {
  const growth = second[name] / first[name];
  console.log(`[compile-work] ${name} for each lowered expression of a copy: ${second[name].toFixed(1)} (limit ${limit}), growth ${growth.toFixed(3)} (limit ${MAX_GROWTH})`);
  if (second[name] > limit) fail(`the compiler does more work for the same code: ${second[name].toFixed(1)} ${name} for each lowered expression, limit ${limit}. See the comment in scripts/ci/compile-work-check.js.`);
  if (growth > MAX_GROWTH) fail(`the ${name} of a copy grow with the size of the app. See the comment in scripts/ci/compile-work-check.js.`);
}
console.log("[compile-work] ok");

function number(text, pattern, name) {
  const match = text.match(pattern);
  if (!match) fail(`the compile printed no number of ${name}`);
  return Number(match[1]);
}

function fail(message) {
  console.error(`[compile-work] ${message}`);
  process.exit(1);
}

#!/usr/bin/env node

"use strict";

/**
 * Stage attribution benchmark (`npm run benchmark:stages`): where the time of
 * a Ruby compile goes.
 *
 * Why: `npm run benchmark:stable` measures whole compiles, and Haxe's own
 * `--times` table gives wrong absolute seconds on Apple Silicon. This script
 * compiles a few representative workloads with `-D reflaxe_ruby_stage_times`
 * (see src/reflaxe/ruby/compiler/RubyStageTimes.hx), which records the wall
 * clock and the CPU clock of the Haxe process at the compiler's stage
 * boundaries, the self time of a few named sections, and some work counters.
 * The script measures the whole wall time outside the compiler and adds the
 * time before the first mark (`haxe_startup`) and after the last one
 * (`haxe_exit`), so the phases of one compile add up to its wall time.
 *
 * Modes, for each workload:
 * - cold: a direct compile into an empty output directory.
 * - server_first: the first compile through a new `haxe --wait` server.
 * - warm: a compile through that server with no edit.
 * - warm_touched: the same, after the modification time of one source file
 *   changed, so the server types that module and its dependents again.
 *
 * This is investigation evidence from one machine. It has no thresholds and
 * no CI timing gate. `--smoke` (npm run test:stage-times) compiles hello world
 * once and only proves that the instrumentation compiles and that the report
 * has its expected shape.
 *
 * Options:
 *   --samples N   samples for each mode (1 to 10, default 3, or
 *                 HXRUBY_BENCHMARK_SAMPLES)
 *   --only ID     one workload (repeatable)
 *   --no-server   cold compiles only
 *   --smoke       hello world, one cold sample, report shape only
 */

const { spawn, spawnSync } = require("node:child_process");
const { existsSync, mkdirSync, readFileSync, readdirSync, realpathSync, rmSync, statSync, utimesSync, writeFileSync } = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const { delimiter, dirname, join, relative, resolve } = require("node:path");
const { haxeTimeoutMs, killProcessGroup, vendoredReflaxeSrc } = require("../ci/lib/haxe-compile");
const { rubyCompileWorkloads, rubyCompilerArgs } = require("./compile-workloads");

const root = resolve(__dirname, "..", "..");
const options = parseOptions(process.argv.slice(2));
const generated = join(root, "test", ".generated", options.smoke ? "stage_benchmark_smoke" : "stage_benchmark");
const reportPath = join(generated, "stage-benchmark.json");

// A failed compile exits the process from inside a server run, so the server
// and the touched file's original time are restored on exit, not in a finally.
const cleanups = new Set();
process.on("exit", () => cleanups.forEach((cleanup) => cleanup()));
process.on("SIGINT", () => process.exit(130));

// Phases that RubyStageTimes marks, in order. The script adds haxe_startup
// before them and haxe_exit after them.
const compilerPhases = [
  "compiler_typing",
  "program_typing",
  "post_typing",
  "reflaxe_setup",
  "compile_types",
  "compile_end",
  "print",
  "rails_std_support",
  "output_boundary",
  "write_files",
];
const counterNames = ["expressionsLowered", "specialCallLookups", "specialCallClaims", "printFileCalls", "printedCharacters"];

// `touch` is the source file whose modification time changes before each
// warm_touched sample: the main type, a library type, and a model.
const workloads = [
  { id: "hello_world_compile", touch: "Main.hx" },
  { id: "rubyhx_cli_compile", touch: "TextAnalyzer.hx" },
  { id: "railshx_server_compile", touch: join("models", "Todo.hx") },
].filter((workload) => options.only.length === 0 || options.only.includes(workload.id))
  .map((workload) => ({ ...workload, ...rubyCompileWorkloads[workload.id] }));
if (options.only.some((id) => !workloads.some((workload) => workload.id === id))) {
  fail(`unknown workload in --only; known: ${Object.keys(rubyCompileWorkloads).join(", ")}`);
}

main().catch((error) => fail(error.stack || String(error)));

async function main() {
  const launcher = resolveHaxe();
  rmSync(generated, { force: true, recursive: true });
  mkdirSync(generated, { recursive: true });
  const loadBefore = os.loadavg();
  const results = [];
  for (const workload of workloads) {
    const modes = { cold: coldSamples(workload, launcher) };
    if (!options.noServer) Object.assign(modes, await serverSamples(workload, launcher));
    results.push({
      id: workload.id,
      source: relative(root, workload.source),
      rails: workload.rails,
      touchedFile: relative(root, join(workload.source, workload.touch)),
      modes,
    });
  }
  const report = {
    schema: 1,
    generatedAt: new Date().toISOString(),
    sourceSha: outputOf("git", ["rev-parse", "HEAD"]) || null,
    sampleCount: options.samples,
    policy: "Single-machine investigation evidence. No thresholds; compare runs only on the same machine and load.",
    runner: {
      platform: process.platform,
      release: os.release(),
      arch: os.arch(),
      cpu: os.cpus()[0]?.model ?? null,
      cpuCount: os.cpus().length,
      totalMemoryBytes: os.totalmem(),
      loadAverageBefore: loadBefore.map(round3),
      loadAverageAfter: os.loadavg().map(round3),
      node: process.version,
      haxe: outputOf(launcher.command, ["-version"], launcher.env),
      launcher: launcher.kind,
    },
    phaseOrder: ["haxe_startup", ...compilerPhases, "haxe_exit"],
    workloads: results,
  };
  writeFileSync(reportPath, `${JSON.stringify(report, null, 2)}\n`);
  printSummary(report);
  console.log(`[stage-benchmark] machine report: ${relative(root, reportPath)}`);
}

function coldSamples(workload, launcher) {
  const output = join(generated, `${workload.id}-cold`);
  const stageFile = join(generated, `${workload.id}-cold.stages.json`);
  const samples = [];
  for (let index = 0; index < options.samples; index += 1) {
    rmSync(output, { force: true, recursive: true });
    mkdirSync(output, { recursive: true });
    rmSync(stageFile, { force: true });
    const args = rubyCompilerArgs(output, workload, vendoredReflaxeSrc, [`reflaxe_ruby_stage_times=${stageFile}`]);
    const run = timedCompile(launcher, args);
    samples.push(sampleFrom(workload, "cold", stageFile, output, run));
  }
  return modeSummary(samples);
}

// One server per workload. The report path is the same for every compile of
// the server: a define with another value would make the server type
// everything again.
async function serverSamples(workload, launcher) {
  const output = join(generated, `${workload.id}-server`);
  const stageFile = join(generated, `${workload.id}-server.stages.json`);
  mkdirSync(output, { recursive: true });
  const touched = join(workload.source, workload.touch);
  const original = statSync(touched);
  const { server, port } = await startServer(launcher);
  const cleanup = () => {
    utimesSync(touched, original.atime, original.mtime);
    killProcessGroup(server);
  };
  cleanups.add(cleanup);
  try {
    const args = ["--connect", String(port), ...rubyCompilerArgs(output, workload, vendoredReflaxeSrc, [`reflaxe_ruby_stage_times=${stageFile}`])];
    const compile = async (mode) => {
      rmSync(stageFile, { force: true });
      const run = await timedServerCompile(launcher, args);
      return sampleFrom(workload, mode, stageFile, output, run);
    };
    const first = [await compile("server_first")];
    const warm = [];
    for (let index = 0; index < options.samples; index += 1) warm.push(await compile("warm"));
    const touchedSamples = [];
    for (let index = 0; index < options.samples; index += 1) {
      // A later time for each sample: the server types a module again only when its time changed.
      const stamp = Date.now() / 1000 + index + 1;
      utimesSync(touched, stamp, stamp);
      touchedSamples.push(await compile("warm_touched"));
    }
    return { server_first: modeSummary(first), warm: modeSummary(warm), warm_touched: modeSummary(touchedSamples) };
  } finally {
    cleanups.delete(cleanup);
    cleanup();
  }
}

// A cold compile runs under /usr/bin/time when the host has it, for the CPU
// time of the whole process (the compiler cannot see its own exit).
function timedCompile(launcher, args) {
  const env = { ...process.env, ...launcher.env };
  let command = launcher.command;
  let commandArgs = args;
  if (existsSync("/usr/bin/time") && process.platform === "darwin") {
    command = "/usr/bin/time";
    commandArgs = ["-l", launcher.command, ...args];
  } else if (existsSync("/usr/bin/time") && process.platform === "linux") {
    command = "/usr/bin/time";
    commandArgs = ["-f", "__HXRUBY_TIME__ %e %U %S %M", "--", launcher.command, ...args];
  }
  const spawnedAt = Date.now() / 1000;
  const result = spawnSync(command, commandArgs, {
    cwd: root,
    env,
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
    timeout: haxeTimeoutMs(),
    killSignal: "SIGKILL",
  });
  const exitedAt = Date.now() / 1000;
  if (result.error) throw result.error;
  checkCompile(result, args);
  return { spawnedAt, exitedAt, ...processTimes(result.stderr) };
}

function timedServerCompile(launcher, args) {
  return new Promise((resolvePromise, reject) => {
    const spawnedAt = Date.now() / 1000;
    const child = spawn(launcher.command, args, { cwd: root, env: { ...process.env, ...launcher.env }, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    const timer = setTimeout(() => child.kill("SIGKILL"), haxeTimeoutMs());
    child.stdout.on("data", (chunk) => { stdout += chunk; });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("error", reject);
    child.on("close", (status, signal) => {
      clearTimeout(timer);
      const exitedAt = Date.now() / 1000;
      try {
        checkCompile({ status, signal, stdout, stderr }, args);
        resolvePromise({ spawnedAt, exitedAt, totalCpuSeconds: null, peakRssKb: null });
      } catch (error) {
        reject(error);
      }
    });
  });
}

function checkCompile(result, args) {
  if (result.status !== 0) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    fail(`haxe exited ${result.status ?? result.signal}: haxe ${args.join(" ")}`);
  }
}

function processTimes(stderr) {
  const darwin = stderr.match(/([\d.]+)\s+real\s+([\d.]+)\s+user\s+([\d.]+)\s+sys/);
  if (darwin) {
    const rss = Number(stderr.match(/^\s*(\d+)\s+maximum resident set size/m)?.[1] ?? NaN);
    return { totalCpuSeconds: Number(darwin[2]) + Number(darwin[3]), peakRssKb: Number.isFinite(rss) ? Math.round(rss / 1024) : null };
  }
  const linux = stderr.match(/__HXRUBY_TIME__ ([\d.]+) ([\d.]+) ([\d.]+) (\d+)/);
  if (linux) return { totalCpuSeconds: Number(linux[2]) + Number(linux[3]), peakRssKb: Number(linux[4]) };
  return { totalCpuSeconds: null, peakRssKb: null };
}

// Turns the compiler's clock readings into durations, and checks the report.
function sampleFrom(workload, mode, stageFile, output, run) {
  if (!existsSync(stageFile)) fail(`${workload.id}/${mode}: the compile wrote no stage report at ${relative(root, stageFile)}`);
  const stages = JSON.parse(readFileSync(stageFile, "utf8"));
  const where = `${workload.id}/${mode}`;
  if (stages.schema !== 1) fail(`${where}: stage report schema ${stages.schema}, expected 1`);
  const names = (stages.phases ?? []).map((phase) => phase.name);
  if (JSON.stringify(names) !== JSON.stringify(compilerPhases)) fail(`${where}: phases ${names.join(",")}, expected ${compilerPhases.join(",")}`);
  const marks = [...stages.phases, { name: "end", ...stages.end }];
  const cold = mode === "cold";
  const phases = [{
    name: "haxe_startup",
    wallSeconds: marks[0].wall - run.spawnedAt,
    // A new process: its CPU clock started at zero. A server's clock did not.
    cpuSeconds: cold ? marks[0].cpu : null,
  }];
  for (let index = 0; index + 1 < marks.length; index += 1) {
    phases.push({ name: marks[index].name, wallSeconds: marks[index + 1].wall - marks[index].wall, cpuSeconds: marks[index + 1].cpu - marks[index].cpu });
  }
  // /usr/bin/time prints CPU seconds with two decimals, so the rest can come out a little below zero.
  const exitCpu = cold && run.totalCpuSeconds != null ? Math.max(0, run.totalCpuSeconds - stages.end.cpu) : null;
  phases.push({ name: "haxe_exit", wallSeconds: run.exitedAt - stages.end.wall, cpuSeconds: exitCpu });
  const wallSeconds = run.exitedAt - run.spawnedAt;
  const compilerCpu = stages.end.cpu - marks[0].cpu;
  const cpuSeconds = cold && run.totalCpuSeconds != null ? Math.max(run.totalCpuSeconds, stages.end.cpu) : null;
  for (const phase of phases) {
    if (!(phase.wallSeconds > -0.002) || (phase.cpuSeconds != null && !(phase.cpuSeconds > -0.002))) fail(`${where}: negative duration for ${phase.name}`);
    phase.share = phase.wallSeconds / wallSeconds;
  }
  for (const name of counterNames) {
    if (!Number.isInteger(stages.counters?.[name]) || stages.counters[name] < 0) fail(`${where}: counter ${name} is missing`);
  }
  if (stages.counters.expressionsLowered === 0 || stages.counters.printFileCalls === 0) fail(`${where}: the compile lowered or printed nothing`);
  const sections = (stages.sections ?? []).map((section) => {
    if (typeof section.name !== "string" || !Number.isInteger(section.calls) || section.calls < 1 || !(section.wallSeconds >= 0)) {
      fail(`${where}: malformed section ${JSON.stringify(section)}`);
    }
    return { name: section.name, wallSeconds: section.wallSeconds, cpuSeconds: section.cpuSeconds, calls: section.calls };
  }).sort((left, right) => right.cpuSeconds - left.cpuSeconds);
  const sectionWall = sections.reduce((total, section) => total + section.wallSeconds, 0);
  if (sectionWall > stages.end.wall - marks[0].wall + 0.01) fail(`${where}: section self times exceed the compile`);
  const files = directoryStats(output);
  if (files.files === 0) fail(`${where}: the compile wrote no files`);
  return {
    mode,
    wallSeconds,
    cpuSeconds,
    compilerCpuSeconds: compilerCpu,
    peakRssKb: run.peakRssKb,
    outputFiles: files.files,
    outputBytes: files.bytes,
    clockReads: stages.clockReads,
    phases,
    sections,
    counters: stages.counters,
  };
}

// The sample with the median wall time stands for the mode; its phases add up
// to its own wall time, which a median of each phase would not.
function modeSummary(samples) {
  const ordered = [...samples].sort((left, right) => left.wallSeconds - right.wallSeconds);
  const median = ordered[Math.floor((ordered.length - 1) / 2)];
  return {
    medianSampleIndex: samples.indexOf(median),
    wallSeconds: samples.map((sample) => round3(sample.wallSeconds)),
    samples: samples.map(roundSample),
  };
}

function roundSample(sample) {
  return {
    ...sample,
    wallSeconds: round3(sample.wallSeconds),
    cpuSeconds: sample.cpuSeconds == null ? null : round3(sample.cpuSeconds),
    compilerCpuSeconds: round3(sample.compilerCpuSeconds),
    phases: sample.phases.map((phase) => ({
      name: phase.name,
      wallSeconds: round3(phase.wallSeconds),
      cpuSeconds: phase.cpuSeconds == null ? null : round3(phase.cpuSeconds),
      share: round3(phase.share),
    })),
    sections: sample.sections.map((section) => ({ ...section, wallSeconds: round3(section.wallSeconds), cpuSeconds: round3(section.cpuSeconds) })),
  };
}

function printSummary(report) {
  const load = report.runner.loadAverageBefore.join(" ");
  console.log(`[stage-benchmark] ${report.runner.cpu} x${report.runner.cpuCount}, load average ${load}, ${report.runner.launcher}`);
  console.log("[stage-benchmark] each table is the sample with the median wall time; CPU is the Haxe process (the server for warm modes)");
  for (const workload of report.workloads) {
    for (const [mode, summary] of Object.entries(workload.modes)) {
      const sample = summary.samples[summary.medianSampleIndex];
      const cpu = sample.cpuSeconds == null ? `${sample.compilerCpuSeconds.toFixed(2)} s CPU in the compiler` : `${sample.cpuSeconds.toFixed(2)} s CPU`;
      console.log("");
      console.log(`${workload.id} / ${mode}: ${sample.wallSeconds.toFixed(2)} s wall, ${cpu} (wall of each sample: ${summary.wallSeconds.join(", ")} s)`);
      console.log(`  ${"phase".padEnd(18)} ${"wall s".padStart(7)} ${"share".padStart(6)} ${"cpu s".padStart(7)}`);
      for (const phase of sample.phases) {
        const phaseCpu = phase.cpuSeconds == null ? "-" : phase.cpuSeconds.toFixed(3);
        console.log(`  ${phase.name.padEnd(18)} ${phase.wallSeconds.toFixed(3).padStart(7)} ${`${(phase.share * 100).toFixed(1)}%`.padStart(6)} ${phaseCpu.padStart(7)}`);
      }
      const sections = sample.sections.slice(0, 6).map((section) => `${section.name} ${section.cpuSeconds.toFixed(3)} (${section.calls})`);
      console.log(`  top sections, CPU s of self time (calls): ${sections.join(", ")}`);
      const counters = sample.counters;
      console.log(`  counters: ${counters.expressionsLowered} expressions lowered, ${counters.specialCallLookups} special-call lookups (${counters.specialCallClaims} claimed), ${counters.printFileCalls} printFile calls (${counters.printedCharacters} characters), output ${sample.outputFiles} files / ${sample.outputBytes} bytes`);
      const top = [...sample.phases].filter((phase) => phase.cpuSeconds != null)
        .sort((left, right) => right.cpuSeconds - left.cpuSeconds).slice(0, 3)
        .map((phase) => `${phase.name} ${phase.cpuSeconds.toFixed(2)} s CPU`);
      console.log(`  top phases: ${top.join(", ")}`);
    }
  }
}

function resolveHaxe() {
  if (process.env.HXRUBY_HAXE) return { kind: "HXRUBY_HAXE", command: process.env.HXRUBY_HAXE, env: {} };
  const onPath = (process.env.PATH ?? "").split(delimiter).map((dir) => join(dir, "haxe")).find((path) => existsSync(path));
  if (!onPath) fail("haxe is not on PATH");
  if (!isLixShim(onPath)) return { kind: "haxe on PATH", command: onPath, env: {} };
  // The lix shim costs about 0.25 s of Node startup for each compile. Its
  // `--run show-version` names the compiler it starts, as HXRuby's compile
  // server reads it. No workload uses `-lib`, so the arguments stay the same.
  const std = outputOf(onPath, ["--run", "show-version"]).match(/^-cp (.+)$/m)?.[1];
  const binary = std ? join(dirname(std), "haxe") : null;
  if (binary && existsSync(binary)) return { kind: "Haxe binary behind the lix shim", command: binary, env: { HAXE_STD_PATH: std } };
  return { kind: "lix shim", command: onPath, env: {} };
}

function isLixShim(path) {
  try {
    const real = realpathSync(path);
    return real.includes("haxeshim") || readFileSync(real).subarray(0, 4096).toString("latin1").includes("haxeshim");
  } catch {
    return false;
  }
}

async function startServer(launcher) {
  let lastError = null;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const port = await freePort();
    const server = spawn(launcher.command, ["--wait", String(port)], {
      cwd: root,
      env: { ...process.env, ...launcher.env },
      detached: process.platform !== "win32",
      stdio: "ignore",
    });
    const deadline = Date.now() + 30_000;
    while (Date.now() < deadline && server.exitCode == null && server.signalCode == null) {
      if (await canConnect(port)) return { server, port };
      await new Promise((resolvePromise) => setTimeout(resolvePromise, 100));
    }
    killProcessGroup(server);
    lastError = new Error(`haxe --wait ${port} did not accept connections`);
  }
  throw lastError;
}

function freePort() {
  return new Promise((resolvePromise, reject) => {
    const probe = net.createServer();
    probe.once("error", reject);
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => resolvePromise(port));
    });
  });
}

function canConnect(port) {
  return new Promise((resolvePromise) => {
    const socket = net.connect(port, "127.0.0.1");
    socket.once("connect", () => {
      socket.destroy();
      resolvePromise(true);
    });
    socket.once("error", () => resolvePromise(false));
  });
}

function directoryStats(directory) {
  return readdirSync(directory, { withFileTypes: true }).reduce((total, entry) => {
    const path = join(directory, entry.name);
    const next = entry.isDirectory() ? directoryStats(path) : { bytes: entry.isFile() ? statSync(path).size : 0, files: entry.isFile() ? 1 : 0 };
    return { bytes: total.bytes + next.bytes, files: total.files + next.files };
  }, { bytes: 0, files: 0 });
}

function outputOf(command, args, env = {}) {
  const result = spawnSync(command, args, { cwd: root, env: { ...process.env, ...env }, encoding: "utf8" });
  return result.status === 0 ? result.stdout.trim() : "";
}

function parseOptions(args) {
  const parsed = { samples: Number(process.env.HXRUBY_BENCHMARK_SAMPLES ?? "3"), only: [], noServer: false, smoke: false };
  for (let index = 0; index < args.length; index += 1) {
    if (args[index] === "--samples") parsed.samples = Number(args[++index]);
    else if (args[index] === "--only") parsed.only.push(args[++index]);
    else if (args[index] === "--no-server") parsed.noServer = true;
    else if (args[index] === "--smoke") parsed.smoke = true;
    else fail(`unknown option ${args[index]}`);
  }
  if (parsed.smoke) Object.assign(parsed, { samples: 1, only: ["hello_world_compile"], noServer: true });
  if (!Number.isInteger(parsed.samples) || parsed.samples < 1 || parsed.samples > 10) fail("--samples must be an integer from 1 to 10");
  return parsed;
}

function round3(value) {
  return Math.round(value * 1000) / 1000;
}

function fail(message) {
  console.error(`[stage-benchmark] ERROR: ${message}`);
  process.exit(1);
}

// Shared Haxe compile plumbing for the scripts under scripts/ci.
//
// Why this module exists:
// - Every smoke used to carry its own Reflaxe candidate list that fell back to sibling checkouts
//   (../haxe.elixir.codex, ../wt-c07bfa5c, ../haxe.rust). A local run could then pass with a broken
//   vendored Reflaxe, because the retry loop silently moved on to a sibling copy and dropped the
//   compiler diagnostic. CI has no sibling checkouts, so local and hosted runs tested different code.
// - No smoke bounded its `haxe` child process, so a hung compiler held a lane until the job timeout.
//
// The contract is small on purpose:
// - `vendoredReflaxeSrc` is the only Reflaxe source a CI script may compile against.
// - `reflaxeCandidates` holds exactly that one path. It stays a list so the migrated scripts keep
//   their existing shape; there is no second candidate to retry with.
// - `spawnSyncBounded` is `child_process.spawnSync` plus a timeout for `haxe` processes.
// - `spawnBounded` is the asynchronous form, for harnesses that run several compiles at once.
// - `reportHaxeFailure` prints the compiler output of a failed compile that the caller allowed to fail.

const { spawn, spawnSync } = require("node:child_process");
const { basename, join, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..", "..");
const vendoredReflaxeSrc = join(root, "vendor", "reflaxe", "src");
const reflaxeCandidates = Object.freeze([vendoredReflaxeSrc]);

const defaultHaxeTimeoutSeconds = 600;
const haxeTimeoutEnv = "HXRUBY_CI_HAXE_TIMEOUT_SECONDS";
// Exit status of coreutils `timeout`, so a wrapper can tell a hang from a compile error.
const timeoutExitStatus = 124;

function haxeTimeoutMs() {
  const raw = process.env[haxeTimeoutEnv];
  if (raw == null || raw === "") {
    return defaultHaxeTimeoutSeconds * 1000;
  }
  const seconds = Number(raw);
  if (!Number.isFinite(seconds) || seconds <= 0) {
    console.error(`[haxe-compile] ${haxeTimeoutEnv} must be a positive number of seconds; got ${JSON.stringify(raw)}.`);
    process.exit(1);
  }
  return Math.round(seconds * 1000);
}

function isHaxeCommand(command) {
  return basename(String(command)).replace(/\.(cmd|exe)$/i, "") === "haxe";
}

function outputText(value) {
  return value == null ? "" : value.toString();
}

function reportHaxeFailure(result) {
  process.stdout.write(outputText(result.stdout));
  process.stderr.write(outputText(result.stderr));
}

// Same arguments and result as `child_process.spawnSync`. Other commands pass through unchanged.
// A `haxe` process that is still running at the timeout is never an expected test outcome, so the
// script stops there with the captured output instead of handing a half-result to a negative test.
function spawnSyncBounded(command, args, options = {}) {
  if (!isHaxeCommand(command) || options.timeout != null) {
    return spawnSync(command, args, options);
  }
  const timeout = haxeTimeoutMs();
  const result = spawnSync(command, args, { ...options, timeout, killSignal: "SIGKILL" });
  if (result.error?.code === "ETIMEDOUT") {
    stopOrphanedCompilers();
    reportHaxeFailure(result);
    console.error(`[haxe-compile] haxe did not finish within ${timeout / 1000}s and was stopped: haxe ${(args ?? []).join(" ")}`);
    console.error(`[haxe-compile] Set ${haxeTimeoutEnv} to change the limit.`);
    process.exit(timeoutExitStatus);
  }
  return result;
}

// `haxe` is the lix shim, a process that starts the real compiler. The timeout of `spawnSync` stops only
// the shim, and the compiler goes on without a parent. A process group of its own would need no search,
// but then Ctrl-C in a terminal would not reach the compiler. So this stops each `haxe` that has lost its
// parent and is still in the process group of this script. A compile of another terminal has another group.
function stopOrphanedCompilers() {
  if (process.platform === "win32") return;
  const table = spawnSync("ps", ["-axo", "pid=,ppid=,pgid=,comm="], { encoding: "utf8" }).stdout ?? "";
  const processes = table.split("\n").map((line) => line.trim().split(/\s+/)).map(([pid, parent, group, ...name]) => (
    { pid: Number(pid), parent: Number(parent), group: Number(group), name: basename(name.join(" ")) }
  ));
  const own = processes.find((entry) => entry.pid === process.pid);
  for (const { pid, parent, group, name } of processes) {
    if (own == null || parent !== 1 || group !== own.group || name !== "haxe") continue;
    try {
      process.kill(pid, "SIGKILL");
    } catch (_error) {
      // It ended between the two calls.
    }
  }
}

// The processes that `spawnBounded` started and that still run.
const running = new Set();

// Asynchronous form for harnesses that run several processes at once. It captures output as UTF-8 text
// and always resolves: `{ status, signal, stdout, stderr, timedOut }`. The caller owns reporting, so a
// worker pool can keep its output in a fixed order. `timedOut` is true when the process was stopped at its timeout.
function spawnBounded(command, args, options = {}) {
  const timeout = isHaxeCommand(command) && options.timeout == null ? haxeTimeoutMs() : options.timeout;
  return new Promise((resolvePromise) => {
    // In CI `haxe` is the lix shim, a Node process that starts the real compiler. Killing only the
    // shim leaves the compiler running with the pipes open, so `close` never fires. Start the child
    // in its own process group and stop the whole group on timeout.
    const child = spawn(command, args, { ...options, detached: process.platform !== "win32", stdio: ["ignore", "pipe", "pipe"] });
    running.add(child);
    let stdout = "";
    let stderr = "";
    let timedOut = false;
    let settled = false;
    const timer = timeout == null ? null : setTimeout(() => {
      timedOut = true;
      killProcessGroup(child);
    }, timeout);
    const settle = (status, signal) => {
      if (settled) return;
      settled = true;
      running.delete(child);
      if (timer != null) clearTimeout(timer);
      if (timedOut) {
        stderr += `[haxe-compile] ${command} did not finish within ${timeout / 1000}s and was stopped. Set ${haxeTimeoutEnv} to change the limit.\n`;
      }
      resolvePromise({ status, signal, stdout, stderr, timedOut });
    };
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => { stdout += chunk; });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("error", (error) => {
      stderr += `[haxe-compile] unable to run ${command}: ${error.message}\n`;
      settle(null, null);
    });
    child.on("close", settle);
  });
}

// A signal to the harness does not reach the children, because each one has its own process group.
// A harness calls this function when it is interrupted.
function stopRunningProcesses() {
  for (const child of running) killProcessGroup(child);
}

function killProcessGroup(child) {
  try {
    if (process.platform !== "win32" && child.pid != null) {
      process.kill(-child.pid, "SIGKILL");
      return;
    }
  } catch (_error) {
    // The group is already gone; fall back to the direct child.
  }
  child.kill("SIGKILL");
}

module.exports = {
  killProcessGroup,
  haxeTimeoutMs,
  reflaxeCandidates,
  reportHaxeFailure,
  spawnBounded,
  spawnSyncBounded,
  stopRunningProcesses,
  vendoredReflaxeSrc,
};

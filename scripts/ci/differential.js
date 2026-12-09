#!/usr/bin/env node

"use strict";

/**
 * Differential lane: run each fixture program on the Haxe interpreter and as
 * compiled Ruby, and report every difference in stdout or exit status.
 *
 * Why: a compiler bug can produce Ruby that loads without an error and still
 * computes the wrong value. Snapshots compare generated text, so they accept
 * such code. This lane uses `haxe --interp` as the oracle: the same Main.hx
 * must print the same bytes and exit the same way under both Ruby profiles.
 *
 * What it does not prove: effects the program does not print, stderr text,
 * timing, or code the fixtures do not run. See test/differential/README.md.
 *
 * Exit status: 0 when every fixture+profile matches or differs exactly as
 * test/differential/known-differences.json lists; 1 when anything else
 * happens, including a listed entry that now matches (shrink-only: remove
 * it); 2 for a usage or setup error.
 */

const { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "differential");
const knownPath = join(fixtureRoot, "known-differences.json");
const workRoot = join(root, "test", ".generated", "differential");
// Only the vendored Reflaxe is valid here. A sibling checkout could hide a
// packaging gap or compile with a different Reflaxe revision.
const reflaxeSrc = join(root, "vendor", "reflaxe", "src");
const profiles = ["ruby_first", "portable"];
const listedStatuses = ["DIFF", "COMPILE-FAIL", "TIMEOUT"];
const haxeBin = process.env.HAXE_BIN || "haxe";
const rubyBin = process.env.RUBY_BIN || "ruby";

class SetupError extends Error {}

function positiveInteger(text, label) {
  if (!/^[1-9][0-9]*$/.test(String(text))) throw new SetupError(`${label} must be a positive integer, got '${text}'`);
  return Number(text);
}

function parseArgs(argv) {
  const options = {
    jobs: positiveInteger(process.env.DIFFERENTIAL_JOBS ?? "3", "DIFFERENTIAL_JOBS"),
    runTimeoutMs: positiveInteger(process.env.DIFFERENTIAL_RUN_TIMEOUT_MS ?? "30000", "DIFFERENTIAL_RUN_TIMEOUT_MS"),
    compileTimeoutMs: positiveInteger(process.env.DIFFERENTIAL_COMPILE_TIMEOUT_MS ?? "300000", "DIFFERENTIAL_COMPILE_TIMEOUT_MS"),
    fixtures: [],
    defines: [],
    verbose: false,
    help: false,
  };
  for (let index = 0; index < argv.length; index += 1) {
    const value = argv[index];
    const next = () => {
      index += 1;
      if (index >= argv.length) throw new SetupError(`${value} needs a value`);
      return argv[index];
    };
    if (value === "--fixture") options.fixtures.push(next());
    else if (value === "--define" || value === "-D") {
      const define = next();
      if (!/^[A-Za-z_][A-Za-z0-9_]*(=[A-Za-z0-9_:.]+)?$/.test(define)) throw new SetupError(`--define takes NAME or NAME=VALUE, got '${define}'`);
      options.defines.push(define);
    }
    else if (value === "--jobs" || value === "-j") options.jobs = positiveInteger(next(), value);
    else if (value === "--verbose" || value === "-v") options.verbose = true;
    else if (value === "--help" || value === "-h") options.help = true;
    else throw new SetupError(`unknown argument ${value}`);
  }
  return options;
}

const usage = `Usage: npm run test:differential -- [options]

Runs every test/differential/<name>/Main.hx with \`haxe --interp\` and as Ruby
compiled under the ruby_first and portable profiles, and compares stdout and
exit status.

Options:
  --fixture NAME   run only this fixture (repeatable)
  -D, --define D   also compile the Ruby side with -D D (repeatable). The
                   oracle is unchanged, so this proves that an opt-in output
                   shape such as reflaxe_ruby_namespace_root=Hx keeps behavior.
  -j, --jobs N     run N fixtures at a time (default 3)
  -v, --verbose    also print the details of known differences
  -h, --help       show this help

Environment: DIFFERENTIAL_JOBS, DIFFERENTIAL_RUN_TIMEOUT_MS (default 30000),
DIFFERENTIAL_COMPILE_TIMEOUT_MS (default 300000), HAXE_BIN, RUBY_BIN.
`;

/** Every subdirectory is a fixture and must hold Main.hx, so a misnamed file cannot silently drop a fixture. */
function listFixtures() {
  const names = readdirSync(fixtureRoot)
    .filter((name) => statSync(join(fixtureRoot, name)).isDirectory())
    .sort();
  for (const name of names) {
    if (!existsSync(join(fixtureRoot, name, "Main.hx"))) throw new SetupError(`fixture ${name} has no Main.hx`);
  }
  if (names.length === 0) throw new SetupError(`no fixtures under ${relative(root, fixtureRoot)}`);
  return names;
}

/**
 * Load and validate the known-differences list before anything runs.
 * Returns a map from "fixture profile" to its entry.
 */
function loadKnown(fixtureNames) {
  const fixtureSet = new Set(fixtureNames);
  const data = JSON.parse(readFileSync(knownPath, "utf8"));
  if (data.schemaVersion !== 1 || !Array.isArray(data.entries)) throw new SetupError("known-differences.json: expected schemaVersion 1 and an entries array");
  const known = new Map();
  for (const entry of data.entries) {
    const label = `known-differences.json: '${entry.fixture}'`;
    if (!fixtureSet.has(entry.fixture)) throw new SetupError(`${label} is not a fixture; remove the entry`);
    if (!Array.isArray(entry.profiles) || entry.profiles.length === 0) throw new SetupError(`${label} needs a profiles array`);
    if (!listedStatuses.includes(entry.status)) throw new SetupError(`${label} has status '${entry.status}'; use ${listedStatuses.join(", ")}`);
    if (typeof entry.reason !== "string" || entry.reason.trim() === "" || entry.reason.includes("\n")) throw new SetupError(`${label} needs a one-line reason`);
    if (entry.intentional === true) {
      // An intentional difference is a documented profile contract, not a bug.
      if (entry.bead !== undefined) throw new SetupError(`${label} is intentional and must not carry a bead`);
      if (typeof entry.doc !== "string" || !existsSync(join(root, entry.doc.split("#")[0]))) throw new SetupError(`${label} is intentional and needs a doc reference to an existing file`);
    } else {
      if (entry.intentional !== undefined || entry.doc !== undefined) throw new SetupError(`${label}: only an entry with "intentional": true takes a doc reference`);
      if (typeof entry.bead !== "string" || !/^(?:haxe_ruby-[a-z0-9]+(?:\.[0-9]+)*|TBD)$/.test(entry.bead)) throw new SetupError(`${label} needs a bead id such as haxe_ruby-jlqg.6 (or "TBD")`);
    }
    for (const profile of entry.profiles) {
      if (!profiles.includes(profile)) throw new SetupError(`${label} names unknown profile '${profile}'`);
      const key = `${entry.fixture} ${profile}`;
      if (known.has(key)) throw new SetupError(`${label} lists profile ${profile} twice`);
      known.set(key, entry);
    }
  }
  return known;
}

/** Run one process with a time limit. Never rejects; a spawn error is reported as a failed run. */
function runProcess(command, args, { cwd, timeoutMs }) {
  return new Promise((resolveRun) => {
    const stdout = [];
    const stderr = [];
    let timedOut = false;
    // In CI `haxe` is the lix shim, a Node process that starts the real compiler. Killing only the
    // shim leaves the compiler running with the pipes open, so `close` never fires. Start the child
    // in its own process group and stop the whole group on timeout.
    const child = spawn(command, args, { cwd, detached: process.platform !== "win32", stdio: ["ignore", "pipe", "pipe"] });
    const timer = setTimeout(() => {
      timedOut = true;
      try {
        process.kill(process.platform === "win32" ? child.pid : -child.pid, "SIGKILL");
      } catch {
        child.kill("SIGKILL");
      }
    }, timeoutMs);
    child.stdout.on("data", (chunk) => stdout.push(chunk));
    child.stderr.on("data", (chunk) => stderr.push(chunk));
    child.on("error", (error) => {
      clearTimeout(timer);
      resolveRun({ status: 127, timedOut: false, stdout: "", stderr: `cannot run ${command}: ${error.message}\n` });
    });
    child.on("close", (code, signal) => {
      clearTimeout(timer);
      resolveRun({
        status: code ?? `signal ${signal}`,
        timedOut,
        stdout: Buffer.concat(stdout).toString("utf8"),
        stderr: Buffer.concat(stderr).toString("utf8"),
      });
    });
  });
}

/**
 * Stdout plus a stable exit-status line, so both compare as one text. A
 * missing final newline is made visible instead of joining the marker line.
 */
/** The message of the oracle's uncaught exception: `Main.hx:5: characters 3-8 : Uncaught exception MESSAGE`. */
function oracleUncaughtMessage(stderr) {
  const match = /: Uncaught exception (.*)$/m.exec(stderr);
  return match ? match[1] : null;
}

/**
 * The message of Ruby's uncaught exception, from the first stderr line
 * `FILE:LINE:in 'METHOD': MESSAGE (CLASS)`. Later lines can quote the source line,
 * which contains the literal message, so only the first line counts.
 */
function rubyUncaughtMessage(stderr) {
  const match = /^.+?:\d+:in [`'][^']*': (.*) \(([A-Za-z0-9_:]+)\)$/.exec(stderr.split("\n", 1)[0]);
  return match ? match[1] : null;
}

function observation(result) {
  const newline = result.stdout === "" || result.stdout.endsWith("\n") ? "" : "\n[no newline at end of stdout]\n";
  return `${result.stdout}${newline}[exit status ${result.status}]\n`;
}

async function runFixture(name, options) {
  const source = join(fixtureRoot, name);
  const work = join(workRoot, name);
  rmSync(work, { recursive: true, force: true });
  mkdirSync(work, { recursive: true });

  // 1. Oracle. Run inside the fixture directory: `-cp DIR --interp` from
  // another directory printed nothing in one test during the review.
  const oracle = await runProcess(haxeBin, ["-main", "Main", "--interp"], { cwd: source, timeoutMs: options.runTimeoutMs });
  writeFileSync(join(work, "oracle.stdout"), oracle.stdout);
  writeFileSync(join(work, "oracle.stderr"), oracle.stderr);
  const expected = observation(oracle);
  writeFileSync(join(work, "oracle.out"), expected);
  // A non-zero oracle exit is valid (Sys.exit, an uncaught throw), but a
  // fixture that does not type-check is a broken fixture, not a difference.
  const oracleProblem = oracle.timedOut
    ? "the oracle ran longer than its limit"
    : oracle.status !== 0 && /: (characters|lines) [0-9-]+ : (?!Uncaught exception)/.test(oracle.stderr) && oracle.stdout === ""
      ? "the oracle did not compile"
      : null;

  const results = [];
  for (const profile of profiles) {
    const dir = join(work, profile);
    const out = join(dir, "out");
    mkdirSync(dir, { recursive: true });
    const result = { fixture: name, profile, dir, status: "MATCH", stage: "-", detail: "" };
    results.push(result);
    if (oracleProblem) {
      result.status = "ORACLE-FAIL";
      result.stage = "oracle";
      result.detail = `${oracleProblem}\n${tail(oracle.stderr)}`;
      continue;
    }

    // 2. Haxe to Ruby.
    const compile = await runProcess(haxeBin, [
      "-D", `ruby_output=${out}`,
      "-D", "reflaxe_runtime",
      "-D", `reflaxe_ruby_profile=${profile}`,
      ...options.defines.flatMap((define) => ["-D", define]),
      "-cp", join(root, "src"),
      "-cp", source,
      "-cp", reflaxeSrc,
      "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro", "reflaxe.ruby.CompilerInit.Start()",
      "-main", "Main",
    ], { cwd: root, timeoutMs: options.compileTimeoutMs });
    writeFileSync(join(dir, "compile.log"), `${compile.stdout}${compile.stderr}`);
    if (compile.timedOut || compile.status !== 0 || !existsSync(join(out, "run.rb"))) {
      result.status = compile.timedOut ? "TIMEOUT" : "COMPILE-FAIL";
      result.stage = "haxe";
      result.detail = `--- compiler output:\n${tail(`${compile.stdout}${compile.stderr}`) || "(none; run.rb was not generated)\n"}`;
      continue;
    }

    // 3. Run the generated program.
    const ruby = await runProcess(rubyBin, [join(out, "run.rb")], { cwd: out, timeoutMs: options.runTimeoutMs });
    writeFileSync(join(dir, "ruby.stdout"), ruby.stdout);
    writeFileSync(join(dir, "ruby.stderr"), ruby.stderr);
    const actual = observation(ruby);
    writeFileSync(join(dir, "ruby.out"), actual);
    const stderrDetail = `${compile.stderr ? `--- compiler stderr:\n${tail(compile.stderr)}` : ""}--- ruby stderr:\n${tail(ruby.stderr) || "(empty)\n"}`;
    if (ruby.timedOut) {
      result.status = "TIMEOUT";
      result.stage = "ruby";
      result.detail = stderrDetail;
    } else if (actual === expected && oracleUncaughtMessage(oracle.stderr) !== null
      && rubyUncaughtMessage(ruby.stderr) !== oracleUncaughtMessage(oracle.stderr)) {
      // Same stdout and exit status, but the interpreter stopped on an uncaught exception and Ruby
      // stopped on a different one (for example a NameError in the generated code), or on none.
      result.status = "DIFF";
      result.stage = "ruby";
      result.detail = `--- uncaught exception: interp ${JSON.stringify(oracleUncaughtMessage(oracle.stderr))}, ruby ${JSON.stringify(rubyUncaughtMessage(ruby.stderr))}\n${stderrDetail}`;
    } else if (actual !== expected) {
      // 4. Compare the two observations byte for byte.
      const diff = spawnSync("diff", ["-u", "-L", "interp", "-L", `ruby (${profile})`, join(work, "oracle.out"), join(dir, "ruby.out")], { encoding: "utf8" });
      result.status = "DIFF";
      result.stage = "ruby";
      result.detail = `${diff.stdout || "(diff unavailable; compare oracle.out with ruby.out)\n"}${stderrDetail}`;
    }
  }
  return results;
}

function tail(text, lines = 25) {
  if (!text) return "";
  const all = text.replace(/\n$/, "").split("\n");
  return `${all.slice(-lines).join("\n")}\n`;
}

/** Bounded worker pool: at most `jobs` fixtures run at a time. */
async function runAll(names, options) {
  const results = new Map();
  let nextIndex = 0;
  async function worker() {
    while (nextIndex < names.length) {
      const name = names[nextIndex];
      nextIndex += 1;
      results.set(name, await runFixture(name, options));
    }
  }
  await Promise.all(Array.from({ length: Math.min(options.jobs, names.length) }, worker));
  return names.flatMap((name) => results.get(name));
}

/** Decide whether one fixture+profile result is acceptable and why. */
function classify(result, entry) {
  if (result.status === "ORACLE-FAIL") return { ok: false, note: "fix the fixture: the oracle must compile and finish", detail: true };
  if (!entry) return result.status === "MATCH" ? { ok: true, note: "" } : { ok: false, note: "unexpected", detail: true };
  const kind = entry.intentional ? `intentional, ${entry.doc}` : `known, ${entry.bead}`;
  if (result.status === "MATCH") return { ok: false, note: `NOW MATCHES: remove ${result.profile} from its known-differences.json entry (${kind})` };
  if (result.status !== entry.status) return { ok: false, note: `unexpected; listed as ${entry.status} (${kind})`, detail: true };
  return { ok: true, listed: entry.intentional ? "intentional" : "known", note: `${kind}: ${entry.reason}` };
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  if (options.help) {
    process.stdout.write(usage);
    return 0;
  }
  if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) throw new SetupError(`vendored Reflaxe not found at ${relative(root, reflaxeSrc)}`);
  const allNames = listFixtures();
  const known = loadKnown(allNames);
  for (const name of options.fixtures) {
    if (!allNames.includes(name)) throw new SetupError(`unknown fixture: ${name}`);
  }
  const names = options.fixtures.length > 0 ? allNames.filter((name) => options.fixtures.includes(name)) : allNames;

  const started = Date.now();
  console.log(`[differential] ${names.length} fixture(s) x ${profiles.length} profiles; jobs ${options.jobs}; run timeout ${options.runTimeoutMs}ms${options.defines.length > 0 ? `; defines ${options.defines.join(" ")}` : ""}`);
  const results = await runAll(names, options);

  const counts = { match: 0, known: 0, intentional: 0, bad: 0 };
  const details = [];
  for (const result of results) {
    const verdict = classify(result, known.get(`${result.fixture} ${result.profile}`));
    if (!verdict.ok) counts.bad += 1;
    else if (verdict.listed) counts[verdict.listed] += 1;
    else counts.match += 1;
    if (verdict.detail || (options.verbose && verdict.listed)) details.push(result);
    const line = `${result.status.padEnd(12)} ${`${result.fixture} [${result.profile}]`.padEnd(48)} ${verdict.note}`.trimEnd();
    if (!verdict.ok || verdict.listed || options.verbose) console.log(verdict.ok ? line : `${line}  <== FAIL`);
  }
  for (const result of details) {
    console.log(`\n=== ${result.status} ${result.fixture} [${result.profile}] (stage: ${result.stage}; files: ${relative(root, result.dir)})`);
    process.stdout.write(result.detail);
  }

  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  console.log(`\n[differential] ${results.length} fixture+profile run(s): ${counts.match} match, ${counts.known} known bug(s), ${counts.intentional} intentional difference(s), ${counts.bad} need attention; ${seconds}s`);
  console.log(counts.bad === 0 ? "[differential] PASS" : "[differential] FAIL");
  return counts.bad === 0 ? 0 : 1;
}

main().then(
  (code) => { process.exitCode = code; },
  (error) => {
    if (!(error instanceof SetupError)) throw error;
    console.error(`[differential] ${error.message}`);
    process.exitCode = 2;
  },
);

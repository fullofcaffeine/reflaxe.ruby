#!/usr/bin/env node

// Compiles the cases of test/fixtures/negative and compares what the compiler
// prints with the text that each case expects.
//
// Why this script exists: a snapshot shows the Ruby of a correct program. It
// cannot show the error for a wrong one. These cases own that text: the message
// with its code, the file, the line, and the columns.
//
// A case is a directory `<area>/<case>` with real Haxe files. The script finds
// the cases; there is no list. test/fixtures/negative/README.md has the rules:
//
//   Main.hx, ...    the program. The files of the case win over other class paths.
//   compile.hxml    optional: more compiler arguments, for example `-cp` or `-D`.
//                   Haxe reads the paths from the repository root.
//   expected.txt    line 1 is `compile fails` or `compile passes`. The other
//                   lines are all diagnostics of the compile (see `normalize`).
//
// The compare is exact, so one case can hold many mistakes that Haxe reports in
// one compile: when one of them is no longer reported, the text differs. Each
// case is a separate cold compile. A compile server does not fit: it does not
// repeat a macro warning for a module that it kept.
//
// Usage:
//   npm run test:negative                            all cases
//   npm run test:negative -- AREA AREA/CASE ...      some cases
//   npm run test:negative -- --list                  the names
//   UPDATE_NEGATIVE=1 npm run test:negative -- AREA/CASE   write expected.txt
//
// HXRUBY_NEGATIVE_WORKERS sets how many compiles run at once.

const { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { spawnBounded, stopRunningProcesses, vendoredReflaxeSrc } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const casesDir = "test/fixtures/negative";
const outputRoot = "test/.generated/negative";
const workersEnv = "HXRUBY_NEGATIVE_WORKERS";
const defaultWorkers = 4;
const update = process.env.UPDATE_NEGATIVE === "1";

const directories = (path) => readdirSync(join(root, path), { withFileTypes: true })
  .filter((entry) => entry.isDirectory()).map((entry) => entry.name).sort();

function stop(message) {
  console.error(`[negative] ${message}`);
  process.exit(1);
}

/** All cases as `area/case`, and the filters of the command line applied to them. */
function selectCases(filters) {
  const all = directories(casesDir).flatMap((area) => directories(join(casesDir, area)).map((name) => `${area}/${name}`));
  if (all.length === 0) stop(`${casesDir} has no cases.`);
  for (const filter of filters) {
    if (!all.some((name) => matches(name, filter))) stop(`no case matches "${filter}". Use --list to print the names.`);
  }
  return filters.length === 0 ? all : all.filter((name) => filters.some((filter) => matches(name, filter)));
}

function matches(name, filter) {
  const wanted = filter.replace(/\/$/, "").replace(`${casesDir}/`, "");
  return name === wanted || name.startsWith(`${wanted}/`);
}

function compileArguments(name) {
  const caseDir = `${casesDir}/${name}`;
  const options = `${caseDir}/compile.hxml`;
  return [
    "-D", `ruby_output=${outputRoot}/${name}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_rails",
    "-cp", "src",
    ...(existsSync(join(root, options)) ? [options] : []),
    "-cp", caseDir,
    "-cp", relative(root, vendoredReflaxeSrc),
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", "Main",
  ];
}

/**
 * The diagnostics (standard error) in the form of expected.txt. A path in the case is
 * relative to the case. A path outside it is relative to the repository and has
 * no line, because an unrelated edit of a std file must not change the text.
 */
function normalize(name, result) {
  const lines = result.stderr
    .replaceAll(`${root}/`, "")
    .split("\n")
    .map((line) => line.trimEnd())
    .filter((line) => line !== "")
    .map((line) => (line.trimStart().startsWith(`${casesDir}/${name}/`)
      ? line.replace(`${casesDir}/${name}/`, "")
      : line.replace(/^(\s*[^\s:]+\.hx):\d+: (?:characters \d+(?:-\d+)?|lines \d+-\d+) :/, "$1 :")));
  return `${[result.status === 0 ? "compile passes" : "compile fails", ...lines].join("\n")}\n`;
}

const indent = (text) => text.trimEnd().split("\n").map((line) => `    ${line}`).join("\n");

/** Runs one case. Returns the text of the failure, or null. */
async function runCase(name) {
  const expectedPath = join(root, casesDir, name, "expected.txt");
  const outputDir = join(root, outputRoot, name);
  rmSync(outputDir, { force: true, recursive: true });
  const args = compileArguments(name);
  const result = await spawnBounded("haxe", args, { cwd: root });
  rmSync(outputDir, { force: true, recursive: true });
  const actual = normalize(name, result);
  const failure = (message, ...parts) => [
    `[negative] FAILED ${name}: ${message}`,
    ...parts,
    `  run it again:  npm run test:negative -- ${name}`,
    `  the compile:   haxe ${args.map((arg) => (/[()]/.test(arg) ? `'${arg}'` : arg)).join(" ")}`,
  ].join("\n");
  const everything = `${actual}${result.stdout}`;
  const printed = `  the compiler printed:\n${indent(everything)}`;

  // These are never an expected result, so UPDATE_NEGATIVE cannot store them.
  if (result.status == null || result.timedOut) return failure("the compiler did not finish", printed);
  if (everything.includes("Uncaught exception")) return failure("a macro threw an exception instead of a diagnostic at the source", printed);

  const expected = existsSync(expectedPath) ? readFileSync(expectedPath, "utf8") : null;
  if (actual === expected) return null;
  if (update) {
    writeFileSync(expectedPath, actual);
    console.log(`[negative] wrote ${casesDir}/${name}/expected.txt (${actual.split("\n")[0]})`);
    return null;
  }
  if (expected == null) {
    return failure("expected.txt is missing", printed, `  write it with:  UPDATE_NEGATIVE=1 npm run test:negative -- ${name}`);
  }
  const expectedLines = expected.split("\n");
  const actualLines = actual.split("\n");
  const only = (lines, others) => lines.filter((line) => !others.includes(line));
  const section = (title, lines) => (lines.length === 0 ? [] : [`  ${title}\n${indent(lines.join("\n"))}`]);
  const missing = only(expectedLines, actualLines);
  const extra = only(actualLines, expectedLines);
  return failure(
    "the diagnostics are different",
    ...section("expected, but not printed:", missing),
    ...section("printed, but not expected:", extra),
    ...(missing.length + extra.length === 0 ? ["  the lines are the same, but their order or number is different", printed] : []),
    `  if the change is correct:  UPDATE_NEGATIVE=1 npm run test:negative -- ${name}`,
  );
}

async function main() {
  const options = process.argv.slice(2);
  const unknown = options.find((option) => option.startsWith("-") && option !== "--list");
  if (unknown) stop(`unknown option ${unknown}. Use --list, or the names of areas and cases.`);
  const cases = selectCases(options.filter((option) => option !== "--list"));
  if (options.includes("--list")) {
    console.log(cases.join("\n"));
    return;
  }
  const raw = process.env[workersEnv] || String(defaultWorkers);
  if (!/^[1-9]\d*$/.test(raw)) stop(`${workersEnv} must be a positive integer; got ${JSON.stringify(raw)}.`);
  const workers = Math.min(Number(raw), cases.length);

  const startedAt = Date.now();
  const failures = new Array(cases.length).fill(null);
  let next = 0;
  // Two compiles that start at once can both try to create a shared parent.
  for (const area of new Set(cases.map((name) => name.split("/")[0]))) mkdirSync(join(root, outputRoot, area), { recursive: true });
  await Promise.all(Array.from({ length: workers }, async () => {
    while (next < cases.length) {
      const index = next;
      next += 1;
      failures[index] = await runCase(cases[index]);
    }
  }));

  const failed = failures.filter((failure) => failure != null);
  for (const failure of failed) console.error(`${failure}\n`);
  const seconds = ((Date.now() - startedAt) / 1000).toFixed(1);
  if (failed.length > 0) stop(`${failed.length} of ${cases.length} cases failed (${workers} at once, ${seconds}s)`);
  console.log(`[negative] OK (${cases.length} cases, ${workers} at once, ${seconds}s)`);
}

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    stopRunningProcesses();
    process.exit(130);
  });
}

main().catch((error) => {
  stopRunningProcesses();
  console.error(error);
  process.exit(1);
});

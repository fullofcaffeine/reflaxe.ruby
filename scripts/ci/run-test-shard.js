#!/usr/bin/env node

"use strict";

/**
 * Runs one CI shard of the `npm test` lanes.
 *
 * `npm test` stays the complete local chain. CI splits the same lanes into the
 * shards of `scripts/ci/test-shards.json`: lanes that start no Ruby process run
 * once, and lanes that execute Ruby run on every supported Ruby line. The
 * manifest lists every lane of `npm test` in the same order, with its Ruby
 * sensitivity, its shard, and the reason for the classification.
 *
 * The runner validates the manifest against `package.json` before it runs a
 * lane. A lane added to `npm test` but not to the manifest, or a manifest lane
 * that `npm test` no longer runs, stops every shard, so the two lists cannot
 * drift and no lane can silently drop out of CI.
 *
 * By default the lanes run one after another in `npm test` order, and the first
 * failing lane stops the shard with that lane's exit code. In CI a shard with
 * `jobs` in the manifest runs that many lanes at a time. It then runs every lane
 * also after a failure, and prints the output of a lane in one piece. Lanes with
 * `alone` run first, one after another. The remaining lanes with the same
 * `uses` keep their order. Every prerequisite runs before its dependent lane.
 *
 * Usage:
 *   node scripts/ci/run-test-shard.js --shard <id>      run one shard
 *   node scripts/ci/run-test-shard.js --shard <id> --jobs 3   as in CI
 *   node scripts/ci/run-test-shard.js --shard <id> --dry-run
 *   node scripts/ci/run-test-shard.js --list            print every shard and lane
 *
 * `--root <dir>` points the runner at another project root (used by the
 * self-check, `npm run test:test-shards`).
 */

const { spawn, spawnSync } = require("node:child_process");
const { mkdirSync, readFileSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");

const repositoryRoot = resolve(__dirname, "..", "..");
const manifestRelativePath = join("scripts", "ci", "test-shards.json");
const npmCommand = process.platform === "win32" ? "npm.cmd" : "npm";
const sensitivities = new Set(["sensitive", "insensitive"]);
// every-ci-branch: one job per Ruby line in the support matrix. one-primary-branch:
// one job on one primary Ruby line. The self-check reads the workflow matrix to
// prove each shard runs where its coverage value says.
const rubyCoverages = new Set(["every-ci-branch", "one-primary-branch"]);

/**
 * Split `scripts.test` into its lane names. Every `&&` part must be a plain
 * `npm run <lane>`: a bare command in the chain would have no manifest entry,
 * so it is reported as an error instead of being skipped.
 */
function npmTestLanes(testScript) {
  const lanes = [];
  const errors = [];
  if (typeof testScript !== "string" || testScript.trim() === "") {
    return { lanes, errors: ["package.json scripts.test is missing"] };
  }
  for (const part of testScript.split("&&").map((value) => value.trim())) {
    const match = part.match(/^npm run ([\w:.-]+)$/);
    if (match) lanes.push(match[1]);
    else errors.push(`package.json scripts.test part is not a plain "npm run <lane>": ${part}`);
  }
  return { lanes, errors };
}

/** Return every reason why `manifest` does not describe the `npm test` chain of `packageJson`. */
function validateManifest(manifest, packageJson) {
  const errors = [];
  if (manifest?.schemaVersion !== 1) errors.push("test shard manifest schemaVersion must be 1");

  const shards = Array.isArray(manifest?.shards) ? manifest.shards : [];
  if (shards.length === 0) errors.push("test shard manifest must declare shards");
  const shardById = new Map();
  for (const shard of shards) {
    if (typeof shard?.id !== "string" || !/^[a-z][a-z0-9-]*$/.test(shard.id)) {
      errors.push(`shard id must be lower-case kebab case: ${JSON.stringify(shard?.id)}`);
      continue;
    }
    if (shardById.has(shard.id)) errors.push(`duplicate shard id ${shard.id}`);
    if (!rubyCoverages.has(shard.rubyCoverage)) errors.push(`shard ${shard.id} has unknown rubyCoverage ${JSON.stringify(shard.rubyCoverage)}`);
    if (typeof shard.description !== "string" || shard.description.trim() === "") errors.push(`shard ${shard.id} lacks a description`);
    if (shard.jobs !== undefined && !(Number.isInteger(shard.jobs) && shard.jobs > 0)) errors.push(`shard ${shard.id} jobs must be a positive number`);
    shardById.set(shard.id, shard);
  }

  const lanes = Array.isArray(manifest?.lanes) ? manifest.lanes : [];
  const scripts = packageJson?.scripts ?? {};
  const seen = new Set();
  const position = new Map();
  lanes.forEach((lane, index) => {
    const name = lane?.script;
    if (typeof name !== "string") {
      errors.push(`lane ${index} lacks a script name`);
      return;
    }
    if (seen.has(name)) errors.push(`lane ${name} is listed more than once`);
    seen.add(name);
    position.set(name, index);
    if (!scripts[name]) errors.push(`lane ${name} is not an npm script in package.json`);
    if (!sensitivities.has(lane.sensitivity)) errors.push(`lane ${name} has unknown sensitivity ${JSON.stringify(lane.sensitivity)}`);
    if (typeof lane.reason !== "string" || lane.reason.trim() === "") errors.push(`lane ${name} lacks a classification reason`);
    if (lane.alone !== undefined && lane.alone !== true) errors.push(`lane ${name} alone must be true or absent`);
    if (lane.uses !== undefined && (typeof lane.uses !== "string" || lane.uses === "")) errors.push(`lane ${name} uses must name a shared resource`);
    const shard = shardById.get(lane.shard);
    if (!shard) {
      errors.push(`lane ${name} names unknown shard ${JSON.stringify(lane.shard)}`);
      return;
    }
    // A lane that starts Ruby can behave differently on each Ruby line, so it
    // must run in a shard that covers every supported line.
    if (lane.sensitivity === "sensitive" && shard.rubyCoverage !== "every-ci-branch") {
      errors.push(`Ruby-sensitive lane ${name} is in shard ${shard.id}, which does not run on every CI Ruby branch`);
    }
  });
  // A lane that reads what an earlier lane wrote must stay in the same job, after it.
  for (const lane of lanes) {
    for (const required of lane?.requires ?? []) {
      const requiredLane = lanes.find((candidate) => candidate?.script === required);
      if (!requiredLane) errors.push(`lane ${lane.script} requires unknown lane ${required}`);
      else if (required === lane.script) errors.push(`lane ${lane.script} requires itself`);
      else if (requiredLane.shard !== lane.shard) errors.push(`lane ${lane.script} requires ${required}, which runs in shard ${requiredLane.shard} instead of ${lane.shard}`);
      else if (position.get(required) > position.get(lane.script)) errors.push(`lane ${lane.script} requires ${required}, which runs after it`);
      else if (lane.alone && !requiredLane.alone) errors.push(`lane ${lane.script} runs alone, so its prerequisite ${required} must also run alone`);
    }
  }
  for (const shard of shards) {
    if (!lanes.some((lane) => lane?.shard === shard.id)) errors.push(`shard ${shard.id} has no lanes`);
  }

  const chain = npmTestLanes(scripts.test);
  errors.push(...chain.errors);
  const listed = lanes.map((lane) => lane?.script);
  const listedSet = new Set(listed);
  const chainSet = new Set(chain.lanes);
  for (const name of chain.lanes) {
    if (!listedSet.has(name)) errors.push(`npm test lane ${name} is missing from ${manifestRelativePath}`);
  }
  for (const name of listed) {
    if (typeof name === "string" && !chainSet.has(name)) errors.push(`manifest lane ${name} is not part of npm test`);
  }
  const duplicateInChain = chain.lanes.filter((name, index) => chain.lanes.indexOf(name) !== index);
  for (const name of new Set(duplicateInChain)) errors.push(`npm test runs lane ${name} more than once`);
  if (errors.length === 0) {
    const mismatch = chain.lanes.findIndex((name, index) => listed[index] !== name);
    if (mismatch !== -1) {
      errors.push(`manifest lane order differs from npm test at position ${mismatch}: npm test runs ${chain.lanes[mismatch]}, manifest lists ${listed[mismatch]}`);
    }
  }
  return errors;
}

function loadProject(root) {
  const packageJson = JSON.parse(readFileSync(join(root, "package.json"), "utf8"));
  const manifest = JSON.parse(readFileSync(join(root, manifestRelativePath), "utf8"));
  return { manifest, packageJson };
}

function shardLanes(manifest, shardId) {
  return manifest.lanes.filter((lane) => lane.shard === shardId);
}

function parseArgs(argv) {
  const options = { root: repositoryRoot, dryRun: false, list: false };
  for (let index = 0; index < argv.length; index += 1) {
    const value = argv[index];
    const next = () => {
      index += 1;
      if (index >= argv.length) throw new Error(`${value} requires a value`);
      return argv[index];
    };
    if (value === "--shard") options.shard = next();
    else if (value === "--root") options.root = resolve(next());
    else if (value === "--jobs") {
      options.jobs = Number(next());
      if (!Number.isInteger(options.jobs) || options.jobs < 1) throw new Error("--jobs needs a number, such as 3");
    }
    else if (value === "--dry-run") options.dryRun = true;
    else if (value === "--list") options.list = true;
    else throw new Error(`unknown argument ${value}`);
  }
  if (!options.list && !options.shard) throw new Error("--shard <id> or --list is required");
  return options;
}

/**
 * The order for several lanes at a time: `alone` runs first, one lane after
 * another; then each entry of `chains` is a list of lanes that keep their order.
 */
function planLanes(lanes) {
  const alone = lanes.filter((lane) => lane.alone);
  const chains = [];
  for (const lane of lanes) {
    if (lane.alone) continue;
    const linked = chains.filter((chain) => chain.some((other) => (
      (lane.uses !== undefined && other.uses === lane.uses) || (lane.requires ?? []).includes(other.script)
    )));
    for (const chain of linked) chains.splice(chains.indexOf(chain), 1);
    chains.push([...linked.flat(), lane]);
  }
  return { alone, chains };
}

/** Runs the lanes `jobs` at a time and returns their results in the order in which they ended. */
async function runTogether(lanes, jobs, root, github) {
  const results = [];
  const { alone, chains } = planLanes(lanes);
  const runLane = (lane) => new Promise((done) => {
    const started = Date.now();
    const output = [];
    let problem = null;
    const child = spawn(npmCommand, ["run", lane.script], { cwd: root, stdio: ["ignore", "pipe", "pipe"] });
    child.stdout.on("data", (data) => output.push(data));
    child.stderr.on("data", (data) => output.push(data));
    child.on("error", (error) => { problem = error; });
    child.on("close", (status, signal) => {
      const durationMs = Date.now() - started;
      const exitCode = problem ? 1 : status ?? 1;
      results.push({ script: lane.script, exitCode, signal: signal ?? null, durationMs });
      const title = `${results.length}/${lanes.length} npm run ${lane.script}`;
      const folded = github && exitCode === 0;
      console.log(folded ? `::group::${title}` : `[test-shard] ${title}`);
      process.stdout.write(Buffer.concat(output));
      if (problem) console.error(`[test-shard] ${problem.message}`);
      if (folded) console.log("::endgroup::");
      if (exitCode === 0) console.log(`[test-shard] ok ${lane.script} ${seconds(durationMs)}`);
      else reportFailure(lane.script, signal ? `signal ${signal}` : `exit ${exitCode}`, durationMs, "", github);
      done();
    });
  });
  for (const lane of alone) await runLane(lane);
  const waiting = [...chains];
  await Promise.all(Array.from({ length: jobs }, async () => {
    while (waiting.length > 0) {
      for (const lane of waiting.shift()) await runLane(lane);
    }
  }));
  return results;
}

function reportFailure(script, reason, durationMs, rest, github) {
  const message = `lane ${script} failed (${reason}) after ${seconds(durationMs)}${rest}`;
  if (github) console.log(`::error title=Test shard::${message}`);
  console.error(`[test-shard] FAILED ${message}`);
}

function seconds(milliseconds) {
  return `${(milliseconds / 1000).toFixed(1)}s`;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const { manifest, packageJson } = loadProject(options.root);
  const errors = validateManifest(manifest, packageJson);
  if (errors.length > 0) {
    for (const error of errors) console.error(`[test-shard] ${error}`);
    console.error(`[test-shard] ${manifestRelativePath} must list every npm test lane once, in order; see docs/testing-strategy.md`);
    process.exit(2);
  }

  if (options.list) {
    for (const shard of manifest.shards) {
      const lanes = shardLanes(manifest, shard.id);
      console.log(`${shard.id} (${shard.rubyCoverage}, ${lanes.length} lanes): ${shard.description}`);
      for (const lane of lanes) console.log(`  ${lane.script} [${lane.sensitivity}]`);
    }
    return;
  }

  const shard = manifest.shards.find((candidate) => candidate.id === options.shard);
  if (!shard) {
    console.error(`[test-shard] unknown shard ${options.shard}; known: ${manifest.shards.map((candidate) => candidate.id).join(", ")}`);
    process.exit(2);
  }
  const lanes = shardLanes(manifest, shard.id);
  console.log(`[test-shard] ${shard.id}: ${lanes.length} lanes (${shard.rubyCoverage})`);
  const github = process.env.GITHUB_ACTIONS === "true";
  const jobs = options.jobs ?? (github ? shard.jobs ?? 1 : 1);
  if (options.dryRun) {
    const { alone, chains } = jobs > 1 ? planLanes(lanes) : { alone: lanes, chains: [] };
    for (const lane of alone) console.log(`[test-shard] would run npm run ${lane.script}`);
    for (const chain of chains) console.log(`[test-shard] would run ${chain.map((lane) => `npm run ${lane.script}`).join(", then ")} (${jobs} at a time)`);
    return;
  }

  const started = Date.now();
  const results = jobs > 1 ? await runTogether(lanes, jobs, options.root, github) : [];
  let failure = results.find((result) => result.exitCode !== 0) ?? null;
  for (const [index, lane] of (jobs > 1 ? [] : lanes).entries()) {
    const label = `${index + 1}/${lanes.length} npm run ${lane.script}`;
    if (github) console.log(`::group::${label}`);
    else console.log(`[test-shard] ${label}`);
    const laneStarted = Date.now();
    const result = spawnSync(npmCommand, ["run", lane.script], { cwd: options.root, stdio: "inherit" });
    const durationMs = Date.now() - laneStarted;
    const exitCode = result.status ?? 1;
    if (github) console.log("::endgroup::");
    results.push({ script: lane.script, exitCode, signal: result.signal ?? null, durationMs });
    if (result.error || exitCode !== 0) {
      failure = { script: lane.script, exitCode, durationMs };
      const reason = result.error ? result.error.message : result.signal ? `signal ${result.signal}` : `exit ${exitCode}`;
      reportFailure(lane.script, reason, durationMs, `; later lanes of shard ${shard.id} did not run`, github);
      break;
    }
    console.log(`[test-shard] ok ${lane.script} ${seconds(durationMs)}`);
  }

  const report = {
    schemaVersion: 1,
    shard: shard.id,
    rubyCoverage: shard.rubyCoverage,
    outcome: failure ? "fail" : "pass",
    failedLane: failure?.script ?? null,
    plannedLanes: lanes.map((lane) => lane.script),
    results,
    durationMs: Date.now() - started,
  };
  const reportDirectory = join(options.root, "test", ".generated", "test-shards");
  mkdirSync(reportDirectory, { recursive: true });
  writeFileSync(join(reportDirectory, `${shard.id}.json`), `${JSON.stringify(report, null, 2)}\n`);
  console.log(`[test-shard] ${shard.id} ${report.outcome}: ${results.length}/${lanes.length} lanes in ${seconds(report.durationMs)}`);
  const failed = results.filter((result) => result.exitCode !== 0).map((result) => result.script);
  if (failed.length > 1) console.error(`[test-shard] FAILED lanes: ${failed.join(", ")}`);
  process.exit(failure ? failure.exitCode || 1 : 0);
}

if (require.main === module) {
  main().catch((error) => {
    console.error(`[test-shard] ${error.message}`);
    process.exit(2);
  });
}

module.exports = { manifestRelativePath, npmTestLanes, planLanes, rubyCoverages, sensitivities, shardLanes, validateManifest };

#!/usr/bin/env node
"use strict";

// Runs the lanes of `npm run test:rails-runtime` several at a time.
//
// CI runs this script for each supported Ruby line. One after another, the lanes
// need 14 to 19 of the 20 minutes of the job, so a slow runner cancelled it.
//
// package.json owns the list: this script reads the `&&` chain and refuses a part
// that it does not know, so no lane can drop out of CI. The chain itself still
// runs the lanes one after another, for a computer that has other work.
//
//   node scripts/ci/run-rails-runtime.js             three lanes at a time
//   node scripts/ci/run-rails-runtime.js --workers 2
//   node scripts/ci/run-rails-runtime.js --dry-run   print the order

const { spawn } = require("node:child_process");
const { readFileSync } = require("node:fs");
const { resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");

// This lane installs the Rails gems on a new runner, so it runs before the others.
const first = "test:plain-rails-claims";

// These lanes use the generated todoapp in one directory. The first one writes it.
const oneAfterAnother = ["test:rails-integration", "test:migration-adoption-parity", "test:routes-generator"];

const args = process.argv.slice(2);
const dryRun = args.includes("--dry-run");
const workersAt = args.indexOf("--workers");
const workers = workersAt < 0 ? 3 : Number(args[workersAt + 1]);
if (!Number.isInteger(workers) || workers < 1) fail("--workers needs a number, such as 3.");

const chain = JSON.parse(readFileSync(resolve(root, "package.json"), "utf8")).scripts["test:rails-runtime"];
const lanes = chain.split("&&").map((part) => {
  const lane = part.trim().match(/^REQUIRE_RAILS=1 npm run ([\w:.-]+)$/);
  if (lane == null) fail(`package.json scripts.test:rails-runtime has a part that is not "REQUIRE_RAILS=1 npm run <lane>": ${part.trim()}`);
  return lane[1];
});
for (const lane of [first, ...oneAfterAnother]) {
  if (!lanes.includes(lane)) fail(`package.json scripts.test:rails-runtime does not run ${lane}. Correct the list in this script.`);
}

// Each job is a list of lanes that run in this order.
const jobs = [];
for (const lane of lanes) {
  if (lane === first) continue;
  if (!oneAfterAnother.includes(lane)) jobs.push([lane]);
  else if (lane === oneAfterAnother[0]) jobs.push(oneAfterAnother);
}

if (dryRun) {
  console.log([[first], ...jobs].map((job) => job.join(", then ")).join("\n"));
} else {
  main();
}

async function main() {
  const started = Date.now();
  const failed = [];
  await runJob([first], failed);
  // Without Rails, each other lane fails for the same reason.
  if (failed.length === 0) {
    const waiting = [...jobs];
    const worker = async () => {
      while (waiting.length > 0) await runJob(waiting.shift(), failed);
    };
    await Promise.all(Array.from({ length: workers }, worker));
  }
  if (failed.length > 0) fail(`failed: ${failed.join(", ")}`);
  console.log(`[rails-runtime] OK (${lanes.length} lanes, ${workers} at a time, ${seconds(started)}s)`);
}

async function runJob(job, failed) {
  for (const lane of job) {
    if (!(await runLane(lane))) failed.push(lane);
  }
}

// Prints the output of a lane in one piece, because several lanes run together.
function runLane(lane) {
  return new Promise((done) => {
    const started = Date.now();
    const output = [];
    console.log(`[rails-runtime] start ${lane}`);
    const child = spawn("npm", ["run", lane], { cwd: root, env: { ...process.env, REQUIRE_RAILS: "1" }, stdio: ["ignore", "pipe", "pipe"] });
    child.stdout.on("data", (data) => output.push(data));
    child.stderr.on("data", (data) => output.push(data));
    child.on("error", (error) => output.push(Buffer.from(`${error.stack}\n`)));
    child.on("close", (status) => {
      const passed = status === 0;
      const folded = passed && process.env.GITHUB_ACTIONS === "true";
      console.log(`${folded ? "::group::" : ""}[rails-runtime] ${passed ? "PASS" : "FAIL"} ${lane} ${seconds(started)}s`);
      process.stdout.write(Buffer.concat(output));
      if (folded) console.log("::endgroup::");
      done(passed);
    });
  });
}

function seconds(started) {
  return Math.round((Date.now() - started) / 1000);
}

function fail(message) {
  console.error(`[rails-runtime] ${message}`);
  process.exit(1);
}

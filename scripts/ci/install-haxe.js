#!/usr/bin/env node

// Installs the exact Haxe version of a CI job through the locked `lix` package:
//
//   node scripts/ci/install-haxe.js 4.3.7
//
// `lix download` gets Neko and Haxe from GitHub and has no retry of its own, so
// one lost connection failed a whole job. Each command has three attempts and a
// time limit. The version check at the end has only one: a wrong version is not
// a network fault.

const { spawnSync } = require("node:child_process");
const { appendFileSync } = require("node:fs");
const path = require("node:path");

const ATTEMPTS = 3;
const TIME_LIMIT_MS = 120_000;

const version = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(version ?? "")) {
  console.error("usage: node scripts/ci/install-haxe.js <exact Haxe version>");
  process.exit(2);
}

// The install hook of Haxe runs `lix` by name in a child process.
const bin = path.resolve("node_modules/.bin");
const env = { ...process.env, PATH: `${bin}${path.delimiter}${process.env.PATH}` };

for (const args of [["download"], ["download", "haxe", version], ["use", "haxe", version]]) {
  run(args);
}

const actual = spawnSync("haxe", ["-version"], { env, encoding: "utf8" });
const found = `${actual.stdout ?? ""}`.trim();
if (actual.status !== 0 || found !== version) {
  console.error(`[install-haxe] expected Haxe ${version}, found "${found}" ${actual.error ?? actual.stderr ?? ""}`);
  process.exit(1);
}
if (process.env.GITHUB_PATH) {
  appendFileSync(process.env.GITHUB_PATH, `${bin}\n`);
}
console.log(`[install-haxe] Haxe ${version}`);

function run(args) {
  const label = `lix ${args.join(" ")}`;
  for (let attempt = 1; attempt <= ATTEMPTS; attempt += 1) {
    const result = spawnSync(path.join(bin, "lix"), args, { env, stdio: "inherit", timeout: TIME_LIMIT_MS, killSignal: "SIGKILL" });
    if (result.status === 0) {
      return;
    }
    const reason = result.error?.code === "ETIMEDOUT" ? "reached its time limit" : `failed with status ${result.status}`;
    console.log(`::warning::${label}: attempt ${attempt} of ${ATTEMPTS} ${reason}`);
  }
  process.exit(1);
}

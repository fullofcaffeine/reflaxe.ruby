#!/usr/bin/env node

// Entry point for the migration adoption parity gate on SQLite.
//
// The Ruby driver next to this file does the work. This wrapper owns only the
// dependency policy, which follows the other Rails runtime lanes:
// - It uses the todoapp reference bundle (exact Rails, sqlite3, and Prism from
//   its tracked lock) instead of a second Gemfile.
// - Without that bundle it skips with a message. REQUIRE_RAILS=1 installs the
//   bundle and makes every later failure fatal.
const { existsSync, mkdirSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const generatedDir = join(root, "test", ".generated", "migration_adoption_sqlite_parity");
const gemfile = join(root, "examples", "todoapp_rails", "build", "rails", "Gemfile");
const driver = join(root, "scripts", "ci", "migration-adoption-sqlite-parity.rb");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const env = { ...process.env, BUNDLE_GEMFILE: gemfile };

if (!existsSync(`${gemfile}.lock`)) {
  console.error(`[migration-adoption-parity] The reference bundle lock is missing: ${gemfile}.lock`);
  process.exit(1);
}

const probe = run("bundle", ["exec", "ruby", "-e", 'require "rails"; require "sqlite3"; gem "prism"'], { allowFailure: true });
if (probe.status !== 0) {
  if (!requireRails) {
    console.log("[migration-adoption-parity] Rails, sqlite3, or Prism is unavailable in the reference bundle; skipped the database comparison.");
    console.log("[migration-adoption-parity] Set REQUIRE_RAILS=1 to install the bundle and make this lane mandatory.");
    process.exit(0);
  }
  console.log("[migration-adoption-parity] Reference bundle missing; running bundle install because REQUIRE_RAILS=1.");
  run("bundle", ["install"]);
}

// Every run starts from empty applications and no database.
rmSync(generatedDir, { force: true, recursive: true });
mkdirSync(generatedDir, { recursive: true });
run("bundle", ["exec", "ruby", driver, generatedDir], { inherit: true });

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    env,
    stdio: options.inherit ? "inherit" : ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    if (result.error) console.error(`[migration-adoption-parity] unable to run ${command}: ${result.error.message}`);
    if (result.stdout) process.stdout.write(result.stdout);
    if (result.stderr) process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

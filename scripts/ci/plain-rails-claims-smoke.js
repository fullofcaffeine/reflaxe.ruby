#!/usr/bin/env node
// Runs test/plain_rails_claims_test.rb with the verified Rails version. The
// docs say what plain Rails does with a mistake; that file proves it.
//
// The gems come from a bundle, so that the test sees the supported Rails
// version and no other gem of the machine. Without REQUIRE_RAILS=1 the script
// installs nothing: it runs the test when the gems are there, and skips it when
// they are not.

const { mkdirSync, readFileSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const workDir = join(root, "test", ".generated", "plain_rails_claims");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const { railsVersion } = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8")).railsHx.verifiedRuntime;

mkdirSync(workDir, { recursive: true });
const gemfile = join(workDir, "Gemfile");
writeFileSync(gemfile, [
  'source "https://rubygems.org"',
  "",
  `gem "rails", "${railsVersion}"`,
  'gem "sqlite3", "~> 2.10", ">= 2.10.2"',
  "",
].join("\n"));

const bundle = (args) => spawnSync("bundle", args, { cwd: root, encoding: "utf8", env: { ...process.env, BUNDLE_GEMFILE: gemfile } });

if (bundle(["check"]).status !== 0) {
  if (!requireRails) {
    console.log("[plain-rails-claims] SKIP: the Rails gems are not installed. Set REQUIRE_RAILS=1 to install and require them.");
    process.exit(0);
  }
  const install = bundle(["install"]);
  if (install.status !== 0) {
    process.stderr.write(`${install.stdout}\n${install.stderr}`);
    console.error("[plain-rails-claims] Unable to install the Rails bundle.");
    process.exit(1);
  }
}

const result = bundle(["exec", "ruby", join(root, "test", "plain_rails_claims_test.rb")]);
const summary = (result.stdout ?? "").match(/^(\d+) runs, .*$/m);
const declared = (readFileSync(join(root, "test", "plain_rails_claims_test.rb"), "utf8").match(/^ {2}test "/gm) ?? []).length;
if (result.status !== 0 || !summary || Number(summary[1]) !== declared || !/ 0 skips/.test(summary[0])) {
  process.stdout.write(result.stdout ?? "");
  process.stderr.write(result.stderr ?? "");
  console.error(`[plain-rails-claims] FAILED: all ${declared} tests must run and pass with Rails ${railsVersion}.`);
  process.exit(1);
}
console.log(`[plain-rails-claims] OK: Rails ${railsVersion}: ${summary[0]}`);

#!/usr/bin/env node

// Entry point of `npm run test:migration-databases`: the migration scenario
// table on SQLite, PostgreSQL, and MySQL.
//
// The Ruby driver next to this file compares the databases. This wrapper owns
// the bundle, the one Haxe compile, and the policy for a missing database:
// - SQLite always runs.
// - PostgreSQL and MySQL run when their URL is set. Without a URL the check
//   says that it skipped the database. In CI (CI=true), or with
//   REQUIRE_MIGRATION_DATABASES=1, a missing URL is a failure.
// The databases run at the same time, each in its own process.
const { mkdirSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const label = "[migration-databases]";
const root = resolve(__dirname, "..", "..");
const fixtures = join(root, "test", "fixtures", "migration_database_parity");
const generatedDir = join(root, "test", ".generated", "migration_database_parity");
const compiledDir = join(generatedDir, "compiled");
const driver = join(root, "scripts", "ci", "migration-database-parity.rb");
const required = process.env.CI === "true" || process.env.REQUIRE_MIGRATION_DATABASES === "1";
const env = { ...process.env, BUNDLE_GEMFILE: join(fixtures, "Gemfile"), BUNDLE_FROZEN: "true" };

const adapters = ["sqlite"];
for (const [adapter, variable] of [
  ["postgresql", "HXRUBY_PARITY_POSTGRESQL_URL"],
  ["mysql", "HXRUBY_PARITY_MYSQL_URL"],
]) {
  if (process.env[variable]) {
    adapters.push(adapter);
  } else if (required) {
    console.error(`${label} ${variable} is not set. This run requires every database.`);
    process.exit(1);
  } else {
    console.log(`${label} SKIPPED ${adapter}: set ${variable} to a server where this check can create a database.`);
  }
}

if (run("bundle", ["check"], { allowFailure: true }).status !== 0) {
  console.log(`${label} Installing the locked bundle of the check.`);
  run("bundle", ["install"]);
}

rmSync(generatedDir, { force: true, recursive: true });
mkdirSync(compiledDir, { recursive: true });
run(process.env.HXRUBY_HAXE || "haxe", [
  "-D", `ruby_output=${compiledDir}`,
  "-D", "reflaxe_ruby_rails",
  "-D", "reflaxe_runtime",
  "-D", "reflaxe_ruby_profile=ruby_first",
  "-cp", join(fixtures, "src_haxe"),
  "-cp", join(root, "src"),
  "-cp", join(root, "vendor", "reflaxe", "src"),
  "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
  "--macro", "reflaxe.ruby.CompilerInit.Start()",
  "Scenarios",
]);
run("bundle", ["exec", "ruby", driver, "prepare", generatedDir, join(compiledDir, "db", "migrate")]);

Promise.all(
  adapters.map(
    (adapter) =>
      new Promise((done) => {
        spawn("bundle", ["exec", "ruby", driver, adapter, generatedDir], { cwd: root, env, stdio: "inherit" })
          .on("error", (error) => {
            console.error(`${label} unable to run bundle: ${error.message}`);
            done(1);
          })
          .on("close", (status) => done(status ?? 1));
      })
  )
).then((statuses) => {
  process.exitCode = statuses.some((status) => status !== 0) ? 1 : 0;
});

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8", env });
  if (result.status !== 0 && !options.allowFailure) {
    if (result.error) console.error(`${label} unable to run ${command}: ${result.error.message}`);
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    process.exit(result.status || 1);
  }
  return result;
}

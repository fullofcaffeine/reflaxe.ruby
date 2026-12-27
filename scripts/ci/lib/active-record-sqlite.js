// Runs a Ruby script with real ActiveRecord and SQLite.
//
// The installed gems are enough when Ruby finds both. REQUIRE_RAILS=1 makes the
// run mandatory: a bundle in `workRoot` then installs the ActiveRecord version
// that lib/hxruby/support_matrix.json verifies.

const { readFileSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded: spawnSync } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";

/**
 * Runs `ruby script...args` and returns the number of its `ok` lines, or null when the run is skipped.
 * With `rails`, the script also gets the rest of Rails, such as ActionController.
 */
function runWithActiveRecord({ workRoot, args, expectedChecks, fail, rails = false }) {
  let result;
  const gem = rails ? "rails" : "activerecord";
  if (run("ruby", ["-e", `require "${rails ? "rails" : "active_record"}"; require "active_record"; require "sqlite3"`], fail).status === 0) {
    result = run("ruby", args, fail);
  } else if (!requireRails) {
    return null;
  } else {
    const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
    const gemfile = join(workRoot, "Gemfile");
    writeFileSync(gemfile, [
      'source "https://rubygems.org"',
      `gem "${gem}", "${supportMatrix.railsHx.verifiedRuntime.railsVersion}"`,
      'gem "sqlite3", "~> 2.10", ">= 2.10.2"',
      "",
    ].join("\n"));
    const env = { ...process.env, BUNDLE_GEMFILE: gemfile };
    if (run("bundle", ["check"], fail, env).status !== 0) {
      const install = run("bundle", ["install"], fail, env);
      if (install.status !== 0) {
        process.stderr.write(install.output);
        fail("Unable to install the verified ActiveRecord/SQLite bundle.");
      }
    }
    result = run("bundle", ["exec", "ruby", ...args], fail, env);
  }
  const checks = result.output.split("\n").filter((line) => line.startsWith("ok ")).length;
  if (result.status !== 0 || checks !== expectedChecks) {
    process.stderr.write(result.output);
    fail(`${args[0]} failed or ran ${checks} of ${expectedChecks} checks.`);
  }
  return checks;
}

function run(command, args, fail, env = process.env) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8", env });
  if (result.error) fail(`${command} failed to start: ${result.error.message}`);
  return { status: result.status, output: `${result.stdout}\n${result.stderr}` };
}

module.exports = { runWithActiveRecord };

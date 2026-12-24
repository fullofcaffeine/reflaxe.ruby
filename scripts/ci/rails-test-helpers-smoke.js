#!/usr/bin/env node

// The test helpers of RailsHx in Rails, as Minitest and as RSpec: `includes`,
// the flash, the session, nested attributes in `params`, the job and mail
// assertions, and the time helpers.
//
// test/fixtures/rails_test_helpers has one set of checks for both frameworks. Each
// helper also runs on wrong behaviour of the app, inside `assertRaises`, so a
// helper that cannot fail fails this lane. The snapshot `rails_test_helpers`
// owns the text of both files.

const { rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded: spawnSync, vendoredReflaxeSrc } = require("./lib/haxe-compile");
const { writeRailsHostFiles, writeRuntimeFile } = require("./lib/rails-host-app");
const { requireRailsRanTests } = require("./lib/rails-test-evidence");

const root = resolve(__dirname, "..", "..");
const appDir = join(root, "test", ".generated", "rails_test_helpers");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const env = { ...process.env, RAILS_ENV: "test" };

rmSync(appDir, { force: true, recursive: true });
run("haxe", [
  "-D", `ruby_output=${appDir}`, "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails", "-D", "reflaxe_ruby_strict_test_values",
  "-cp", join(root, "src"), "-cp", join(root, "test", "fixtures", "rails_test_helpers", "src_haxe"), "-cp", vendoredReflaxeSrc,
  "--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()",
  "-main", "Main",
], { cwd: root });

writeRailsHostFiles(appDir, {
  rspec: true,
  minitest: true,
  railties: ["active_job/railtie", "action_mailer/railtie"],
  settings: [
    "config.active_job.queue_adapter = :test",
    "config.action_mailer.delivery_method = :test",
    // RailsHx has no typed form of this Rails method, so the app adds it.
    "config.to_prepare do",
    "  Board.accepts_nested_attributes_for :cards, allow_destroy: true",
    "  Board.accepts_nested_attributes_for :cover",
    "end",
  ],
});
writeRuntimeFile(appDir, "config/routes.rb", `Rails.application.routes.draw do
  root to: ->(_env) { [200, {"content-type" => "text/html"}, ["<h1>ok</h1>"]] }
  resources :boards, only: [:create, :update]
end
`);
const minitest = "test/generated/helpers_haxe_test.rb";
const rspec = "spec/generated/helpers_haxe_spec.rb";
for (const file of [minitest, rspec]) {
  run("ruby", ["-c", file]);
}

if (run("bundle", ["exec", "rspec", "--version"], { allowFailure: true }).status !== 0) {
  if (!requireRails) {
    console.log("[rails-test-helpers] Compiled. Skipped the Rails runs: the rails and rspec-rails gems are not available. REQUIRE_RAILS=1 installs them.");
    process.exit(0);
  }
  run("bundle", ["install"]);
}
run("bundle", ["exec", "ruby", "bin/rails", "generate", "rspec:install"]);
run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"]);
const tests = run("bundle", ["exec", "ruby", "bin/rails", "test", "-v"], { allowFailure: true });
requireRailsRanTests({ label: "rails-test-helpers", appDir, requiredFiles: [minitest], output: tests.stdout + tests.stderr });
const specs = run("bundle", ["exec", "rspec", "--format", "documentation"], { allowFailure: true });
requireRailsRanTests({ label: "rails-test-helpers rspec", framework: "rspec", appDir, requiredFiles: [rspec], output: specs.stdout + specs.stderr });

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: options.cwd ?? appDir, encoding: "utf8", env });
  if (result.status !== 0 && !options.allowFailure) {
    console.error(`[rails-test-helpers] ${command} ${args.join(" ")} failed.\n${result.stdout}${result.stderr}`);
    process.exit(1);
  }
  return result;
}

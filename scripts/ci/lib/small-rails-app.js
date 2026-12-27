"use strict";

// A small Rails app from the output of one fixture, for a lane that proves how
// Rails runs it. The app reuses the Gemfile and Gemfile.lock of the todoapp, so
// a lane needs no other gems. `REQUIRE_RAILS=1` makes the Rails part mandatory.

const { copyFileSync, cpSync, existsSync, mkdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./haxe-compile");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./rails-test-evidence");

const root = resolve(__dirname, "..", "..", "..");
const todoappDir = join(root, "examples", "todoapp_rails", "build", "rails");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";

// The arguments that compile the Haxe sources in `src` to `output`.
function haxeArgs(src, output) {
  return [
    ...["-D", `ruby_output=${output}`, "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails", "-cp", join(root, "src"), "-cp", src],
    ...["-cp", reflaxeCandidates[0], "--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()"],
    ...["-main", "Main"],
  ];
}

function createLane(label) {
  let current = "startup";
  const fail = (message) => {
    console.error(`[${label}] failed during ${current}: ${message}`);
    process.exit(1);
  };
  const stage = (name, callback) => {
    current = name;
    process.stdout.write(`[${label}] stage: ${name}\n`);
    return callback();
  };
  const run = (command, args, options = {}) => {
    const result = spawnSync(command, args, { cwd: root, env: process.env, ...options, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
    if (result.status !== 0 && !options.allowFailure) {
      reportHaxeFailure(result);
      fail(`${command} ${args.join(" ")} exited with ${result.status ?? result.signal}`);
    }
    return result;
  };
  return { label, fail, stage, run };
}

// Compiles `fixture/src_haxe` and puts the output and `fixture/rails` in one app.
// `config` holds more lines for the application class, `requires` more libraries.
// With `sources`, the path of the fixture from the root, the source map names the
// Haxe files in the same way as a compile of that path.
function createApp(lane, { fixture, name, config = "", requires = [], sources = fixture }) {
  const output = join(root, "test", ".generated", name);
  const app = join(root, "test", ".generated", `${name}_app`);
  rmSync(output, { force: true, recursive: true });
  rmSync(app, { force: true, recursive: true });
  lane.run("haxe", haxeArgs(join(sources, "src_haxe"), output));
  for (const part of ["app", "config", "db", "test", "tmp"]) {
    if (existsSync(join(output, part))) cpSync(join(output, part), join(app, part), { recursive: true });
  }
  cpSync(join(fixture, "rails"), app, { recursive: true });
  if (existsSync(join(fixture, "config"))) cpSync(join(fixture, "config"), join(app, "config"), { recursive: true });
  for (const file of ["Gemfile", "Gemfile.lock"]) copyFileSync(join(todoappDir, file), join(app, file));
  writeRailsCommandFiles(app);
  const write = (path, content) => {
    mkdirSync(dirname(join(app, path)), { recursive: true });
    writeFileSync(join(app, path), content);
  };
  write("config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);
  write("config/application.rb", `require_relative "boot"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
${requires.map((library) => `require "${library}"\n`).join("")}
module SmallRailsApp
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.action_controller.allow_forgery_protection = false
    config.autoload_paths << Rails.root.join("app/lib/railshx/generated")
${config}
    # The hxruby runtime is required by path, not autoloaded.
    initializer "railshx.ignore_runtime", before: :set_autoload_paths do
      Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
    end
  end
end
`);
  write("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);
  write("config/database.yml", `test:
  adapter: sqlite3
  database: db/test.sqlite3
`);
  write("app/models/application_record.rb", `class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
end
`);
  write("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
`);
  return app;
}

// False when the gems are not installed and the lane does not require Rails.
function railsAvailable(lane, app) {
  if (lane.run("bundle", ["check"], { cwd: app, allowFailure: true }).status === 0) return true;
  if (requireRails) {
    lane.run("bundle", ["install"], { cwd: app });
    return true;
  }
  process.stdout.write(`[${lane.label}] Rails gems are not available; skipped the Rails app. Set REQUIRE_RAILS=1 to install them.\n`);
  return false;
}

// `lib` holds the `hxruby` gem, which the tests can load.
const railsEnv = { ...process.env, RAILS_ENV: "test", RUBYLIB: join(root, "lib") };

// `-v` prints one line for each test, which the evidence check requires.
function runRailsTests(lane, app) {
  const result = lane.run("bundle", ["exec", "rails", "test", "-v"], { cwd: app, env: railsEnv, allowFailure: true });
  requireRailsRanTests({ label: lane.label, appDir: app, output: `${result.stdout}${result.stderr}` });
}

module.exports = { createApp, createLane, haxeArgs, railsAvailable, railsEnv, root, runRailsTests };

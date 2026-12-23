#!/usr/bin/env node

const {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { checkNegativeFixtures } = require("./lib/negative-fixtures");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./lib/rails-test-evidence");

const root = resolve(__dirname, "..", "..");
const exampleDir = join(root, "examples", "rails_interop_app");
const compiledDir = join(root, "test", ".generated", "rails_interop_compiled");
const appDir = join(root, "test", ".generated", "rails_interop");
const negativeOutputRoot = join(root, "test", ".generated", "rails_interop_negative");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
let currentStage = "startup";

rmSync(compiledDir, { force: true, recursive: true });
rmSync(appDir, { force: true, recursive: true });
rmSync(negativeOutputRoot, { force: true, recursive: true });

stage("compiler", () => compileWithFirstAvailableReflaxe(exampleDir, compiledDir, "Main"));
stage("compiler artifacts", assertCompiledArtifacts);
// Each file in examples/rails_interop_app/negative makes one mistake that
// plain Rails finds only when the page renders (or never) and must fail the
// compile with the error that the file names.
stage("negative fixtures", () => checkNegativeFixtures({
  label: "rails_interop_app",
  fixtureDir: join(exampleDir, "negative"),
  outputRoot: negativeOutputRoot,
  compile: (mainClass, outputDir) => compileOnce(exampleDir, outputDir, mainClass),
}));
stage("materialization", materializeRailsApp);
stage("ruby syntax", () => syntaxCheck([
  "app/controllers/application_controller.rb",
  "app/controllers/legacy_controller.rb",
  "app/controllers/mixed_controller.rb",
  "app/controllers/products_controller.rb",
  "app/lib/railshx/generated/services/typed_stats.rb",
  "app/models/product.rb",
  "app/services/legacy_price_formatter.rb",
  "config/application.rb",
  "config/environment.rb",
  "config/routes.rb",
  "test/controllers/interop_test.rb",
  "test/controllers/products_test.rb",
]));
stage("legacy fixture materialization", () => viewContentCheck("app/views/legacy/home.html.erb", [
  "Legacy ERB, typed Haxe inside.",
  'render partial: "typed_widgets/summary"',
  "Services::TypedStats.confidence_label",
  "Services::TypedStats.summary",
]));

const bundleProbe = stage("bundle probe", () => run("bundle", ["check"], { cwd: appDir, allowFailure: true }));
if (bundleProbe.status !== 0) {
  const message = "Rails bundle is not available for the mixed interop app; skipped runtime Rails test pass.";
  if (requireRails) {
    process.stdout.write("[rails-interop] Rails bundle missing; running bundle install because REQUIRE_RAILS=1.\n");
    stage("bundle install", () => run("bundle", ["install"], { cwd: appDir }));
  } else {
    process.stdout.write(`[rails-interop] ${message}\n`);
    process.stdout.write("[rails-interop] Set REQUIRE_RAILS=1 after installing app gems to make this lane mandatory.\n");
    process.exit(0);
  }
}

// `Product` is a hand-written model behind a Haxe contract, so the request
// tests of its generated controller need its table.
stage("schema load", () => run("bundle", ["exec", "rails", "db:schema:load"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test" },
}));

// `-v` prints one line for each test. The lane requires a passing line for
// every test of the app, because an exit status of 0 does not prove that
// Rails ran them (see lib/rails-test-evidence.js).
const railsTests = stage("request tests", () => run("bundle", ["exec", "rails", "test", "-v"], {
  cwd: appDir,
  allowFailure: true,
  env: { ...process.env, RAILS_ENV: "test" },
}));
requireRailsRanTests({
  label: "rails-interop",
  appDir,
  output: `${railsTests.stdout}${railsTests.stderr}`,
});

function assertCompiledArtifacts() {
  // Generated RailsHx-owned output shape is covered by committed snapshots.
  // This smoke keeps the interop-specific checks: required generated files and
  // proof that Template.external does not emit or overwrite Rails-owned ERB.
  for (const file of [
    "app/controllers/mixed_controller.rb",
    "app/lib/railshx/generated/services/typed_stats.rb",
    "app/lib/railshx/runtime/hxruby/core.rb",
    "app/views/layouts/application.html.erb",
    "app/views/mixed/haxe_shell.html.erb",
    "app/views/typed_widgets/_summary.html.erb",
  ]) {
    if (!existsSync(join(compiledDir, file))) {
      console.error(`Expected Rails interop output file missing: ${file}`);
      process.exit(1);
    }
  }

  if (existsSync(join(compiledDir, "app", "views", "legacy", "_badge.html.erb"))) {
    console.error("Template.external must not emit or overwrite the external legacy ERB partial.");
    process.exit(1);
  }
  if (existsSync(join(compiledDir, "app", "models"))) {
    console.error("The extern contract of the Rails-owned Product model must not emit a file under app/models.");
    process.exit(1);
  }
}

// The Rails-owned side of the app is committed under examples/rails_interop_app/rails:
// app code, ERB, routes and request tests. This function adds only the
// generic host files that any small Rails app needs (Gemfile, boot,
// application and database config), which release-contracts-check.js reads from here.
function materializeRailsApp() {
  copyTree(join(compiledDir, "app"), join(appDir, "app"));
  copyTree(join(exampleDir, "rails"), appDir);

  // `bundle exec rails ...` finds the app through bin/rails. Without it the
  // command prints the `rails new` usage text, exits with 0, and does nothing.
  writeRailsCommandFiles(appDir);

  writeFile("Gemfile", `source "https://rubygems.org"

gem "rails", ">= 7.0"
gem "sqlite3", "~> 2.10", ">= 2.10.2"
gem "propshaft", ">= 0.9"
`);

  writeFile("config.ru", `require_relative "config/environment"

run Rails.application
Rails.application.load_server
`);

  writeFile("Rakefile", `require_relative "config/application"

Rails.application.load_tasks
`);

  writeFile("config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);

  writeFile("config/application.rb", `require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "propshaft"

module HXRubyInterop
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.autoload_paths << Rails.root.join("app/lib/railshx/generated")
    config.eager_load_paths << Rails.root.join("app/lib/railshx/generated")
    config.assets.paths << Rails.root.join("app/assets/stylesheets")
    config.action_controller.allow_forgery_protection = false
  end
end
`);

  writeFile("config/database.yml", `test:
  adapter: sqlite3
  database: db/test.sqlite3
`);

  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);
}

function compileWithFirstAvailableReflaxe(sourceDir, outputDir, mainClass) {
  const result = compileOnce(sourceDir, outputDir, mainClass);
  if (result.status === 0) {
    return result;
  }
  process.stdout.write(result.stdout);
  process.stderr.write(result.stderr);
  console.error("Unable to compile rails_interop_app through Reflaxe.");
  process.exit(1);
}

// One Rails-mode compile; the caller decides what a failure means.
function compileOnce(sourceDir, outputDir, mainClass) {
  const reflaxeSrc = reflaxeCandidates.find((candidate) => existsSync(join(candidate, "reflaxe", "ReflectCompiler.hx")));
  if (!reflaxeSrc) {
    console.error("Unable to compile rails_interop_app; no Reflaxe candidate found.");
    process.exit(1);
  }
  return run("haxe", [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_rails",
    "-cp",
    join(root, "src"),
    "-cp",
    sourceDir,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    mainClass,
  ], { allowFailure: true });
}

function syntaxCheck(relativeFiles) {
  for (const relativeFile of relativeFiles) {
    run("ruby", ["-c", join(appDir, relativeFile)]);
  }
}

function viewContentCheck(relativeFile, expectedLines) {
  const path = join(appDir, relativeFile);
  if (!existsSync(path)) {
    console.error(`Expected Rails interop view file missing: ${path}`);
    process.exit(1);
  }
  const content = readFileSync(path, "utf8");
  for (const expected of expectedLines) {
    if (!content.includes(expected)) {
      console.error(`Rails interop view file missing expected content: ${expected}`);
      process.exit(1);
    }
  }
}

function copyTree(source, target) {
  mkdirSync(target, { recursive: true });
  for (const entry of readdirSync(source, { withFileTypes: true })) {
    const sourcePath = join(source, entry.name);
    const targetPath = join(target, entry.name);
    if (entry.isDirectory()) {
      copyTree(sourcePath, targetPath);
    } else if (entry.isFile()) {
      mkdirSync(dirname(targetPath), { recursive: true });
      copyFileSync(sourcePath, targetPath);
    }
  }
}

function writeFile(relativePath, content) {
  const fullPath = join(appDir, relativePath);
  mkdirSync(dirname(fullPath), { recursive: true });
  writeFileSync(fullPath, content);
}

function stage(name, callback) {
  currentStage = name;
  process.stdout.write(`[rails-interop] stage: ${name}\n`);
  return callback();
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stderr.write(`[rails-interop] failed during ${currentStage}: ${command} ${args.join(" ")}\n`);
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

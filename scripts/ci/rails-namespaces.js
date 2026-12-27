#!/usr/bin/env node

// Rails boots an app whose controllers, models, jobs and mailers are namespaced.
//
// Why: RailsHx emits `controllers.admin.ReportsController` as
// `class Admin::ReportsController` in `app/controllers/admin/reports_controller.rb`
// (the compact form of the Rails generators). The form needs `Admin` to exist
// before the file runs: a plain `require` raises NameError, and only Zeitwerk
// defines `Admin`, from the directory. The snapshots
// (test/snapshots/m1/rails_namespaces) show the output; this lane proves that
// Rails loads it.
//
// What: compile test/fixtures/rails_namespaces/src_haxe, put the output in a
// small Rails app with SQLite and ActiveJob, then
//   1. migrate the database with the Haxe-authored migration;
//   2. run `zeitwerk:check`, which eager loads every file;
//   3. load each namespaced constant first, in its own process, so each
//      artifact kind (controller, model, job, mailer) proves that its namespace loads
//      without help from another file. One booted app forks a child for each
//      constant; the child checks that the namespace is still a pending
//      Zeitwerk autoload before it names the constant;
//   4. run the Rails tests of test/fixtures/rails_namespaces/rails/test and
//      the Haxe-authored test, and require a passing line for each one
//      (lib/rails-test-evidence.js). The request tests post the RailsHx form
//      of `Billing::Invoice` and a Rails scaffold request, so the param key
//      (`billing_invoice`) must be Rails' own. They GET the form from the
//      `new` action, a Haxe method named `newAction` with `@:native("new")`,
//      so the compiler must emit `def new` for it. The Haxe-authored test also
//      proves `fixture`, `put` with `as: "json"`, and `head`: each needs Rails
//      to show that the emitted call does what its name says. The mailer test
//      sends a mail that names no template, and opens each preview as the
//      browser does.
//
// `test:rails-integration` runs this script after the todoapp, with the same
// Rails availability rule: REQUIRE_RAILS=1 makes it mandatory. The app reuses
// the todoapp's Gemfile and Gemfile.lock, so it needs no other gems.

const { copyFileSync, existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./lib/rails-test-evidence");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "fixtures", "rails_namespaces");
const outputDir = join(root, "test", ".generated", "rails_namespaces");
const appDir = join(root, "test", ".generated", "rails_namespaces_app");
const todoappDir = join(root, "examples", "todoapp_rails", "build", "rails");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
// Each constant is loaded first in a fresh process. `Admin` exists only under
// app/controllers; `Billing` has a directory under app/controllers,
// app/models, app/jobs and app/mailers, and Zeitwerk merges them into one module.
const namespacedConstants = [
  "Admin::ReportsController",
  "Billing::InvoicesController",
  "Billing::Invoice",
  "Billing::SettleInvoiceJob",
  "Billing::ReceiptMailer",
  "Reporting::ExportsController",
  "Reporting::ApplicationJob",
  "Reporting::ExportJob",
];
let currentStage = "startup";

stage("compile", compileFixture);
stage("materialize", materializeApp);
stage("ruby syntax", () => {
  for (const file of [
    "app/controllers/admin/reports_controller.rb",
    "app/controllers/billing/invoices_controller.rb",
    "app/controllers/reporting/exports_controller.rb",
    "app/jobs/reporting/export_job.rb",
    "app/models/billing/invoice.rb",
    "app/jobs/billing/settle_invoice_job.rb",
    "app/mailers/billing/receipt_mailer.rb",
    "test/mailers/previews/billing/receipt_mailer_preview.rb",
    "config/routes.rb",
    "db/migrate/20260201000000_create_invoices.rb",
    "test/generated/controllers/billing_invoices_haxe_request_test.rb",
  ]) {
    run("ruby", ["-c", join(appDir, file)]);
  }
});

const bundleProbe = stage("bundle probe", () => run("bundle", ["check"], { cwd: appDir, allowFailure: true }));
if (bundleProbe.status !== 0) {
  if (!requireRails) {
    process.stdout.write("[rails-namespaces] Rails gems are not available; skipped the namespaced Rails app.\n");
    process.stdout.write("[rails-namespaces] Set REQUIRE_RAILS=1 to install the app gems and make this lane mandatory.\n");
    process.exit(0);
  }
  stage("bundle install", () => run("bundle", ["install"], { cwd: appDir }));
}

const railsEnv = { ...process.env, RAILS_ENV: "test" };
stage("migration", () => run("bundle", ["exec", "rails", "db:migrate"], { cwd: appDir, env: railsEnv }));
stage("zeitwerk:check", () => run("bundle", ["exec", "rails", "zeitwerk:check"], { cwd: appDir, env: railsEnv }));
stage("load each namespaced constant first", () => {
  const probe = [
    `${JSON.stringify(namespacedConstants)}.each do |name|`,
    "  namespace = name.split(\"::\").first.to_sym",
    "  pid = fork do",
    "    abort(\"#{namespace} was loaded before #{name}\") unless Object.autoload?(namespace)",
    "    exit(Object.const_get(name).name == name)",
    "  end",
    "  Process.wait(pid)",
    "  abort(\"#{name} did not load as the first constant of its process\") unless $?.success?",
    "  puts \"loaded first: #{name}\"",
    "end",
  ].join("\n");
  const result = run("bundle", ["exec", "rails", "runner", probe], { cwd: appDir, env: railsEnv });
  for (const name of namespacedConstants) {
    if (!result.stdout.includes(`loaded first: ${name}\n`)) {
      fail(`the probe did not report ${name}:\n${result.stdout}`);
    }
  }
});
// `-v` prints one line for each test, which the evidence check requires.
const tests = stage("rails tests", () => run("bundle", ["exec", "rails", "test", "-v"], { cwd: appDir, env: railsEnv, allowFailure: true }));
requireRailsRanTests({
  label: "rails-namespaces",
  appDir,
  requiredFiles: ["test/generated/controllers/billing_invoices_haxe_request_test.rb"],
  output: `${tests.stdout}${tests.stderr}`,
});

function compileFixture() {
  rmSync(outputDir, { force: true, recursive: true });
  const result = run("haxe", [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_rails",
    "-cp",
    join(root, "src"),
    "-cp",
    join(fixtureDir, "src_haxe"),
    "-cp",
    reflaxeCandidates[0],
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ], { allowFailure: true });
  if (result.status !== 0) {
    reportHaxeFailure(result);
    fail("the namespaced fixture did not compile");
  }
}

// The generated `app/`, `config/routes.rb`, `db/migrate` and `test/generated`,
// plus the Rails-owned files that a `rails new` app has: the Gemfile, the boot
// and environment files, `ApplicationRecord`, and the test helper.
function materializeApp() {
  rmSync(appDir, { force: true, recursive: true });
  for (const part of ["app", "config", "db", "test"]) {
    if (existsSync(join(outputDir, part))) {
      copyTree(join(outputDir, part), join(appDir, part));
    }
  }
  copyTree(join(fixtureDir, "rails"), appDir);
  for (const file of ["Gemfile", "Gemfile.lock"]) {
    copyFileSync(join(todoappDir, file), join(appDir, file));
  }
  writeRailsCommandFiles(appDir);
  writeFile("config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);
  writeFile("config/application.rb", `require_relative "boot"
require "rails"
require "active_record/railtie"
require "active_job/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"

module RailsNamespaces
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.action_controller.allow_forgery_protection = false
    config.autoload_paths << Rails.root.join("app/lib")
    config.eager_load_paths << Rails.root.join("app/lib")

    # The hxruby runtime is required by path, not autoloaded.
    initializer "railshx.ignore_runtime", before: :set_autoload_paths do
      Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
    end
  end
end
`);
  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);
  writeFile("config/database.yml", `test:
  adapter: sqlite3
  database: db/test.sqlite3
  pool: 5
  timeout: 5000
`);
  writeFile("app/models/application_record.rb", `class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
end
`);
  writeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

ActiveSupport::TestCase.fixtures :all
`);
}

function copyTree(source, target) {
  mkdirSync(target, { recursive: true });
  for (const entry of readdirSync(source, { withFileTypes: true })) {
    const sourcePath = join(source, entry.name);
    const targetPath = join(target, entry.name);
    if (entry.isDirectory()) {
      copyTree(sourcePath, targetPath);
    } else if (entry.isFile()) {
      copyFileSync(sourcePath, targetPath);
    }
  }
}

function writeFile(relativePath, content) {
  const path = join(appDir, relativePath);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
}

function stage(name, callback) {
  currentStage = name;
  process.stdout.write(`[rails-namespaces] stage: ${name}\n`);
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
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    fail(`${command} ${args.join(" ")} exited with ${result.status ?? result.signal}`);
  }
  return result;
}

function fail(message) {
  console.error(`[rails-namespaces] failed during ${currentStage}: ${message}`);
  process.exit(1);
}

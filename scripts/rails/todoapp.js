#!/usr/bin/env node

const {
  copyFileSync,
  chmodSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
  writeFileSync,
} = require("node:fs");
const { dirname, join, relative, resolve } = require("node:path");
const { spawn, spawnSync } = require("node:child_process");
const { captureTrackedSchema, requireTrackedSchemaUnchanged } = require("../ci/lib/tracked-schema-guard");
const { sourceMapProblems } = require("../ci/lib/source-map-evidence");
const { dependencyDumpArgs, diffSnapshots, inside, readBaseline, readDependencyDump, rebuildReason, saveBaseline } = require("./lib/watch-targets");
const { todoappSourcesArgs } = require("./lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");
const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
const exampleDir = join(root, "examples", "todoapp_rails");
const sourceDir = join(exampleDir, "src");
const buildDir = join(exampleDir, "build");
const tmpDir = join(exampleDir, "tmp");
const compiledDir = join(tmpDir, "compiler");
const compiledClientDir = join(tmpDir, "client");
// The dev loop compiles each target through its own managed `haxe --wait`
// server, so that the two compiles can run side by side. The lifecycle
// lives in lib/hxruby/compile_server.rb, the same code that the packaged
// `hxruby:watch` tasks use; this script calls its command line.
const compileServerScript = join(root, "lib", "hxruby", "compile_server.rb");
const compileServerSessionEnv = "HXRUBY_COMPILE_SERVER_SESSION";
const startedCompileServers = new Set();
let compileServersStopped = false;
let clientCompileProcess = null;
// Watcher and dev-session compiles write Haxe's dependency dump here, one
// directory for each session and target (see scripts/rails/lib/watch-targets.js).
const dependencyDumpRoot = join(tmpDir, "hxruby", "deps");
const appDir = join(buildDir, "rails");
const releaseArchive = join(buildDir, "release", "todoapp_rails_release.tgz");
const port = process.env.PORT ?? "3000";
const bind = process.env.BIND ?? "127.0.0.1";
const reflaxeCandidates = [
  join(root, "vendor", "reflaxe", "src"),
  resolve(root, "..", "haxe.elixir.codex", "vendor", "reflaxe", "src"),
  resolve(root, "..", "wt-c07bfa5c", "vendor", "reflaxe", "src"),
  resolve(root, "..", "haxe.rust", "vendor", "reflaxe", "src"),
];

// The files that each target can read, for the watcher's target rule (see
// scripts/rails/lib/watch-targets.js). They follow the classpaths of the two
// builds: the server reads the compiler (`src/`, its `std/`, Reflaxe and the
// runtime files that the compiler copies) and the app; the client reads the
// app, `std/` (the `railshx.client` library), Genes and its own HXML.
// `trustedRoot` marks a served target: its dump decides only for app files.
const watchTargets = [
  {
    name: "server",
    roots: [join(root, "src"), join(root, "std"), join(root, "runtime"), join(root, "vendor", "reflaxe", "src"), sourceDir],
    trustedRoot: sourceDir,
  },
  {
    name: "client",
    roots: [sourceDir, join(root, "std"), join(root, "vendor", "genes", "src"), join(root, "haxe_libraries"), join(exampleDir, "build-client.hxml")],
    trustedRoot: sourceDir,
  },
].map((target) => ({ ...target, known: null, unknown: true }));
// The materializer copies these files into the Rails app; no compile reads them.
const materializerInputs = [join(sourceDir, "rails"), join(sourceDir, "assets")];

const localesDir = join(sourceDir, "rails", "config", "locales");

const command = process.argv[2] ?? "help";

switch (command) {
  case "compile":
    compileAndMaterialize();
    break;
  case "prepare":
    compileAndMaterialize();
    bundleInstall();
    resetDevelopmentDatabaseIfRequested();
    rails(["db:prepare"]);
    rails(["db:seed"]);
    printReady();
    break;
  case "server":
    ensureApp();
    runStreaming("bundle", ["exec", "ruby", "bin/rails", "server", "-b", bind, "-p", port], { cwd: appDir });
    break;
  case "watch":
    watch().catch((error) => {
      console.error(error.stack ?? error.message ?? String(error));
      process.exit(error.status ?? 1);
    });
    break;
  case "stop-server":
    // `rake todoapp:dev` calls this on exit, in case the watcher never started.
    // By hand it stops the servers that a killed watcher left behind.
    stopCompileServers();
    break;
  case "test":
    compileAndMaterialize();
    bundleInstall();
    runRailsTests();
    break;
  case "production-smoke":
    productionSmoke();
    break;
  case "help":
  case "--help":
  case "-h":
    usage();
    break;
  default:
    console.error(`Unknown todoapp command: ${command}`);
    usage();
    process.exit(1);
}

function compileAndMaterialize() {
  updateTexts();
  // In a dev session the watcher starts after this build (and after bundle,
  // migrate and seed), so it needs the sources as they were before it.
  if (usesCompileServer()) {
    saveBaseline(watchBaselinePath(), snapshot());
  }
  compileHaxe();
  compileClientHaxe();
  materializeRailsApp();
  console.log(`[todoapp] Rails app materialized at ${relative(root, appDir)}`);
}

// Writes `src/i18n/Texts.hx` again when a key of the locale files changed. An
// app with the `hxruby` gem gets this from `hxruby:compile` and the watcher.
function updateTexts() {
  const script = `require "hxruby/generators/translations"
    options = { output: "src/i18n/Texts.hx", package: "i18n", class_name: "Texts", root: ".", paths: ["src/rails/config/locales"], gems: [], locale: nil, force: false }
    texts = HXRuby::Generators::Translations.new(options)
    File.write(options[:output], texts.render) unless texts.current?`;
  const result = run("ruby", ["-I", join(root, "lib"), "-e", script], { cwd: exampleDir, allowFailure: true });
  if (result.status !== 0) {
    // A half-typed locale file must not stop the watcher.
    process.stderr.write(result.stderr);
    if (command !== "watch") process.exit(result.status ?? 1);
  }
}

function serverHaxeArgs(reflaxeSrc) {
  return [
    "-D",
    `ruby_output=${compiledDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_rails",
    // The canonical app opts in to the flow check: a `currentRequired` call in an action that no
    // matching `beforeAction` guard covers is a compile error instead of a nil user at run time.
    "-D",
    "railshx_strict_required_filters",
    // The app source has no Dynamic, unchecked cast, untyped or Reflect access (docs/strict-types.md).
    // build-client.hxml and build-e2e.hxml set the same define.
    "-D",
    "reflaxe_ruby_strict_types",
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
    ...todoappSourcesArgs(sourceDir),
    // The define changes no output; the watcher reads which files the compile used.
    ...(usesCompileServer() ? dependencyDumpArgs(dependencyDumpDir("server")) : []),
  ];
}

// Only the dev loop uses the compile servers: the watcher itself, and a command
// that runs inside a dev session. `rake todoapp:dev` sets the session id before
// its `prepare`, so the watcher adopts the servers that the initial build
// warmed. Without a session id, `compile`, `prepare`, `test` and
// `production-smoke` stay direct.
function usesCompileServer() {
  return command === "watch" || Boolean(process.env[compileServerSessionEnv]);
}

// One id for the dev session: the watcher, and the `prepare` of `rake todoapp:dev`
// that runs before it, share the compile server and the dependency dumps.
function compileServerSession() {
  process.env[compileServerSessionEnv] ??= `${process.pid}-${Date.now()}`;
  return process.env[compileServerSessionEnv];
}

function dependencyDumpDir(target) {
  return join(dependencyDumpRoot, compileServerSession().replace(/[^A-Za-z0-9_-]/g, "_"), target);
}

// Where the `prepare` of `rake todoapp:dev` leaves its source snapshot for the
// watcher: beside the dumps of the session, which are removed together.
function watchBaselinePath() {
  return join(dirname(dependencyDumpDir("server")), "baseline.json");
}

// Empties the dump directory of `target` before its compile, so a failed
// compile leaves no dump. Haxe creates only the last directory of `dump_path`
// and fails the compile when it cannot, so the directory must exist.
function resetDependencyDump(target) {
  const dir = dependencyDumpDir(target);
  rmSync(dir, { force: true, recursive: true });
  mkdirSync(dir, { recursive: true });
}

function compileServerConfig(target) {
  const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
  if (!reflaxeSrc) {
    console.error("Unable to find a Reflaxe source tree for todoapp_rails.");
    process.exit(1);
  }
  return JSON.stringify({
    name: target,
    root,
    args: target === "client" ? clientHaxeArgs() : serverHaxeArgs(reflaxeSrc),
    state_dir: join(tmpDir, "hxruby"),
    // The app sources live inside the repository, so the compiler and library
    // sources whose change must restart the server are named here.
    source_root: root,
    identity_paths: target === "client" ? [join(root, "std"), join(root, "vendor", "genes", "src")] : [join(root, "src"), join(root, "std"), reflaxeSrc],
    session: compileServerSession(),
    owner_pid: process.pid,
  });
}

function compileServerCommand(action, target, extraArgs = []) {
  return [compileServerScript, action, "--config", compileServerConfig(target), ...extraArgs];
}

function stopCompileServers() {
  if (compileServersStopped) {
    return;
  }
  compileServersStopped = true;
  for (const target of watchTargets) {
    spawnSync("ruby", compileServerCommand("stop", target.name), { cwd: root, stdio: "inherit" });
  }
}

// Prepares one compile of `target` through its server: the command line, and a
// reader for the result. The first compile of this process also starts the
// server, or adopts the one that the `prepare` of the session warmed.
function servedCompile(target) {
  resetDependencyDump(target);
  // Beside the dumps of the session, which are removed together.
  const resultPath = join(dirname(dependencyDumpDir(target)), `compile-result-${target}.json`);
  rmSync(resultPath, { force: true });
  const start = startedCompileServers.has(target) ? [] : ["--start"];
  startedCompileServers.add(target);
  return {
    args: compileServerCommand("compile", target, ["--result", resultPath, ...start]),
    result() {
      const result = existsSync(resultPath) ? JSON.parse(readFileSync(resultPath, "utf8")) : null;
      return { elapsed: result?.elapsed_ms ?? "?", label: result?.label ?? "direct" };
    },
  };
}

// Compiles `target` through its server and waits. Returns how it compiled.
function compileThroughServer(target) {
  const compile = servedCompile(target);
  const { status } = spawnSync("ruby", compile.args, { cwd: root, stdio: "inherit" });
  const { elapsed, label } = compile.result();
  if (status !== 0) {
    const error = new Error(`haxe failed with status ${status ?? 1}`);
    error.status = status ?? 1;
    if (command === "watch") {
      throw error;
    }
    process.exit(error.status);
  }
  console.log(`[todoapp] Haxe ${target === "client" ? "client JS " : ""}compiled in ${elapsed} ms (${label})`);
  return label;
}

// Compiles the Ruby target. Returns how it compiled, for the rebuild line.
function compileHaxe() {
  rmSync(compiledDir, { force: true, recursive: true });
  if (usesCompileServer()) {
    return compileThroughServer("server");
  }
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }

    const result = run("haxe", serverHaxeArgs(reflaxeSrc), { allowFailure: true });

    if (result.status === 0) {
      writeCompilerWarnings(result.stderr);
      console.log(`[todoapp] Haxe compiled with ${relative(root, reflaxeSrc)}`);
      return "direct";
    }

    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
  }

  console.error("Unable to compile todoapp_rails through Reflaxe.");
  process.exit(1);
}

// The client arguments. In a dev session the compile also writes its
// dependency dump, as the server compile does.
function clientHaxeArgs() {
  return [join(exampleDir, "build-client.hxml"), ...(usesCompileServer() ? dependencyDumpArgs(dependencyDumpDir("client")) : [])];
}

function compileClientHaxe() {
  rmSync(compiledClientDir, { force: true, recursive: true });
  mkdirSync(compiledClientDir, { recursive: true });
  if (usesCompileServer()) {
    compileThroughServer("client");
    return;
  }
  writeCompilerWarnings(run("haxe", clientHaxeArgs()).stderr);
  console.log("[todoapp] Haxe client JS compiled.");
}

// A successful compile can still print warnings (deprecations, RailsHx
// diagnostics such as a duplicate foreign key). The direct `haxe` runs and the
// client compile of the watcher capture their output, so print it on success too.
function writeCompilerWarnings(stderr) {
  if (stderr && stderr.trim() !== "") {
    process.stderr.write(stderr.endsWith("\n") ? stderr : `${stderr}\n`);
  }
}

// Watcher only: starts the Genes client compile without waiting, so that it
// runs beside the Ruby compile. The two targets share no output and no compile
// server. Resolves with `{ status, output, label }`.
function startClientCompile() {
  rmSync(compiledClientDir, { force: true, recursive: true });
  mkdirSync(compiledClientDir, { recursive: true });
  return new Promise((resolvePromise) => {
    const compile = servedCompile("client");
    const child = spawn("ruby", compile.args, { cwd: root, stdio: ["ignore", "pipe", "pipe"] });
    clientCompileProcess = child;
    let output = "";
    child.stdout.on("data", (chunk) => (output += chunk));
    child.stderr.on("data", (chunk) => (output += chunk));
    const finish = (status) => {
      clientCompileProcess = null;
      resolvePromise({ status, output, label: compile.result().label });
    };
    child.on("error", (error) => {
      output += `${error.message}\n`;
      finish(1);
    });
    child.on("close", (status) => finish(status ?? 1));
  });
}

function materializeRailsApp() {
  for (const path of [
    join(appDir, "app", "haxe_gen"),
    join(appDir, "app", "lib", "railshx"),
    join(appDir, "app", "controllers"),
    join(appDir, "app", "jobs"),
    join(appDir, "app", "mailers"),
    join(appDir, "app", "models"),
    join(appDir, "app", "assets", "stylesheets"),
    join(appDir, "app", "javascript"),
    join(appDir, "app", "views", "todos"),
    join(appDir, "app", "views", "user_mailer"),
    join(appDir, "app", "views", "users"),
    join(appDir, "app", "views", "controllers"),
    join(appDir, "app", "views", "controllers", "todos"),
    join(appDir, "app", "views", "controllers", "users"),
    join(appDir, "config", "initializers", "hxruby_autoload.rb"),
    join(appDir, "config", "initializers", "railshx_haxe_std.rb"),
    join(appDir, "public", "assets"),
    join(appDir, "test", "generated"),
  ]) {
    rmSync(path, { force: true, recursive: true });
  }

  copyTree(join(compiledDir, "app"), join(appDir, "app"));
  copyTree(join(compiledDir, "config"), join(appDir, "config"));
  copyTree(localesDir, join(appDir, "config", "locales"));
  spliceRailsOwnedRouteSnippet();

  copyTree(join(compiledDir, "db", "migrate"), join(appDir, "db", "migrate"));
  // The Haxe lines of errors. The hxruby gem reads the map in development and in tests.
  copyTree(join(compiledDir, "tmp", "hxruby"), join(appDir, "tmp", "hxruby"));

  writeFile("Gemfile", `source "https://rubygems.org"

gem "rails", ">= 7.0"
gem "json", ">= 2.21.2"
gem "sqlite3", "~> 2.10", ">= 2.10.2"
gem "puma", ">= 5.0"
gem "propshaft", ">= 0.9"
gem "importmap-rails", ">= 2.0"
gem "turbo-rails", ">= 2.0"
gem "devise", ">= 4.9"
gem "mutex_m"
gem "ostruct"
`);

  writeFile("config.ru", `require_relative "config/environment"

run Rails.application
Rails.application.load_server
`);

  writeFile("Rakefile", `require_relative "config/application"

Rails.application.load_tasks
`);

  writeFile("AGENTS.md", `# Generated Rails App Instructions

This Rails app is generated from the RailsHx todoapp source in \`examples/todoapp_rails/src/**\`.

- Treat Haxe/HHX in \`../../src/**\` as the source of truth for controllers, models, routes, views, migrations, Haxe-authored tests, and Haxe-authored client/browser code.
- Treat this directory as deployable Rails output: inspect it freely, but make durable behavior changes in \`../../src/**\` or the RailsHx compiler/materializer.
- Generated Ruby/Rails files should look like idiomatic hand-written Rails code. Visible Haxe/compiler scaffolding, synthetic temp names, duplicated metadata, or \`__hx_*\` methods are bugs unless there is a very specific semantic/runtime reason.
- If generated scaffolding is genuinely unavoidable, the generated file must include a concise inline comment explaining why that code exists and what RailsHx feature owns or consumes it.
- Runtime files such as SQLite databases, logs, tmp files, storage, local bundles, and precompiled assets are local state and should not be committed.
- If generated Rails output looks wrong, update the Haxe source, compiler, or materializer, then run \`npm run todoapp:compile\` from the repository root.
`);

  writeFile("config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);

  writeFile("config/application.rb", `require "rails"
require "active_record/railtie"
require "action_dispatch/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "active_job/railtie"
require "action_mailer/railtie"
require "action_cable/engine"
require "propshaft"
require "importmap-rails"
require "turbo-rails"
require "devise"
require "devise/orm/active_record"

# An installed app has \`gem "hxruby"\` in its Gemfile. This app uses the checkout
# around it. The gem adds the Haxe line to errors in development and in tests.
hxruby_checkout = File.expand_path("../../../../../lib", __dir__)
if File.file?(File.join(hxruby_checkout, "hxruby.rb"))
  $LOAD_PATH.unshift(hxruby_checkout)
  require "hxruby"
end

module HXRubyTodoapp
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.assets.paths << Rails.root.join("app/javascript")
    config.action_controller.allow_forgery_protection = false
  end
end
`);

  // The same wiring as in an installed app: `render_autoload_initializer` in lib/hxruby/generators/app.rb.
  writeFile("config/initializers/hxruby_autoload.rb", `# Zeitwerk wiring for the RailsHx support directories.
# Haxe classes that are no Rails class, such as \`Shared::TodoRules\`, are in
# \`generated\`. The files in \`runtime\` are loaded with \`require\`.
Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
Rails.autoloaders.main.push_dir(Rails.root.join("app/lib/railshx/generated"))
`);

  writeFile("config/initializers/devise.rb", `Devise.setup do |config|
  config.mailer_sender = "railshx@example.test"
  config.secret_key = "railshx-todoapp-devise-secret-key-for-generated-fixture-only"
  config.case_insensitive_keys = [:email]
  config.strip_whitespace_keys = [:email]
  config.skip_session_storage = [:http_auth]
  config.stretches = Rails.env.test? ? 1 : 12
  config.reconfirmable = false
  config.expire_all_remember_me_on_sign_out = true
  config.sign_out_via = :delete
  config.responder.error_status = :unprocessable_entity
  config.responder.redirect_status = :see_other
end
`);

  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  writeFile("bin/rails", `#!/usr/bin/env ruby
APP_PATH = File.expand_path("../config/application", __dir__)
require_relative "../config/boot"
require "rails/commands"
`);
  chmodSync(join(appDir, "bin", "rails"), 0o755);

  writeFile("config/database.yml", `development:
  adapter: sqlite3
  database: db/development.sqlite3

test:
  adapter: sqlite3
  database: db/test.sqlite3

production:
  adapter: sqlite3
  database: db/production.sqlite3
`);

  writeFile("config/cable.yml", `development:
  adapter: async

test:
  adapter: test

production:
  adapter: async
`);

  // `:file` writes each mail to tmp/mails, so the sample needs no mail server.
  writeFile("config/environments/development.rb", `Rails.application.configure do
  config.action_mailer.delivery_method = :file
end
`);

  writeFile("config/environments/test.rb", `Rails.application.configure do
  config.active_job.queue_adapter = :test
  config.action_mailer.delivery_method = :test
end
`);

  writeFile("config/environments/production.rb", `Rails.application.configure do
  config.eager_load = true
  config.consider_all_requests_local = false
  config.public_file_server.enabled = true
  config.assets.compile = false
  config.active_support.report_deprecations = false
end
`);

  writeFile("config/importmap.rb", `pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@rails/actioncable", to: "actioncable.esm.js"
pin "railshx/todo_client", to: "railshx/todo_client.js"
pin_all_from "app/javascript/railshx", under: "railshx"
`);

  copyFileSync(
    join(sourceDir, "assets", "stylesheets", "application.css"),
    writeTargetPath("app/assets/stylesheets/application.css")
  );
  writeFile("app/javascript/application.js", `import "@hotwired/turbo-rails"
import("railshx/todo_client")
`);
  copyClientModuleGraph();

writeFile("db/seeds.rb", `owner = User.find_or_create_by!(email: "owner@example.test") do |user|
  user.name = "RailsHx Owner"
  user.role = "admin"
  user.password = "password123"
  user.password_confirmation = "password123"
end

maintainer = User.find_or_create_by!(email: "maintainer@example.test") do |user|
  user.name = "Template Maintainer"
  user.role = "maintainer"
  user.password = "password123"
  user.password_confirmation = "password123"
end

member = User.find_or_create_by!(email: "member@example.test") do |user|
  user.name = "Product Member"
  user.role = "member"
  user.password = "password123"
  user.password_confirmation = "password123"
end

guest = User.find_or_create_by!(email: "guest@example.test") do |user|
  user.name = "Guest Workspace"
  user.role = "guest"
  user.password = "password123"
  user.password_confirmation = "password123"
end

Todo.find_or_create_by!(title: "Ship typed Rails templates", user: owner) do |todo|
  todo.notes = "HHX stays typed in Haxe; ERB is generated for Rails."
  todo.priority = "high"
  todo.is_completed = false
end

Todo.find_or_create_by!(title: "Wire the Rails dev loop", user: maintainer) do |todo|
  todo.notes = "Compile Haxe, run Rails, keep the watcher nearby."
  todo.is_completed = false
end

Todo.find_or_create_by!(title: "Model a typed session seam", user: member) do |todo|
  todo.notes = "Use Rails session and flash stores through typed Haxe facades."
  todo.is_completed = false
end

ChatMessage.find_or_create_by!(body: "Routes, params, and HHX are all typed for this room.", user: owner)
ChatMessage.find_or_create_by!(body: "Turbo gets normal Rails streams; Haxe owns the safer authoring layer.", user: maintainer)
ChatMessage.find_or_create_by!(body: "Turbo Streams carry typed room updates between browsers.", user: member)
ChatMessage.find_or_create_by!(body: "Guest mode is Devise-backed; Haxe just makes the happy path typed.", user: guest)
`);

  writeFile("app/models/application_record.rb", `class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end
`);

  rmSync(writeTargetPath("test"), { force: true, recursive: true });
writeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

ActiveRecord::Migration.maintain_test_schema!

class ActiveSupport::TestCase
  USER_PASSWORD = "password123"

  setup do
    ChatMessage.delete_all
    Todo.delete_all
    User.delete_all
  end

  def create_user!(name:, email:, role: "member")
    User.create!(
      name: name,
      email: email,
      role: role,
      password: USER_PASSWORD,
      password_confirmation: USER_PASSWORD
    )
  end
end

class ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
end
`);
  copyTree(join(sourceDir, "rails", "test"), join(appDir, "test"));
  // The Haxe-authored tests (`src/test_haxe/**`) compile to `test/generated/**`.
  // Copy them after the `test` directory is rebuilt above, so `bin/rails test`
  // runs them next to the hand-written Ruby tests.
  if (existsSync(join(compiledDir, "test"))) {
    copyTree(join(compiledDir, "test"), join(appDir, "test"));
  }
}

function ensureApp() {
  if (!existsSync(join(appDir, "Gemfile")) || !existsSync(join(appDir, "config", "environment.rb"))) {
    console.log("[todoapp] Generated Rails app missing; running prepare first.");
    compileAndMaterialize();
    bundleInstall();
    rails(["db:prepare"]);
    rails(["db:seed"]);
  }
}

function bundleInstall() {
  const check = run("bundle", ["check"], { cwd: appDir, allowFailure: true });
  if (check.status === 0) {
    console.log("[todoapp] Bundle is ready.");
    return;
  }
  runStreaming("bundle", ["install"], { cwd: appDir });
}

// The browser lane sets RAILSHX_TODOAPP_RESET_DB=1. The development `db:prepare`
// also prepares the test database and dumps `db/schema.rb` from it last, so
// both files go: each database is then loaded from the tracked schema, and the
// dump is the same file again.
function resetDevelopmentDatabaseIfRequested() {
  if (process.env.RAILSHX_TODOAPP_RESET_DB !== "1") {
    return;
  }
  removeSqliteDatabase("development");
  removeSqliteDatabase("test");
  console.log("[todoapp] Reset development SQLite DB for deterministic browser test data.");
}

function removeSqliteDatabase(environment) {
  for (const suffix of ["", "-shm", "-wal"]) {
    rmSync(join(appDir, "db", `${environment}.sqlite3${suffix}`), { force: true });
  }
}

// Runs the Rails tests of the app and leaves the tracked `db/schema.rb` as it was.
//
// `db:prepare` dumps the schema in the column order of the test database. A
// test database from an older run can hold another order (Rails 8.1.0 to 8.1.3
// sorted the columns by name; an aborted migration lane leaves a partial
// schema). The test database holds no data to keep, so the lane starts from
// none: Rails loads `db/schema.rb`, applies any newer migration, and dumps.
// The dump differs from the tracked file only when a migration changed and the
// schema was not regenerated, and then the guard says so.
function runRailsTests() {
  const testEnv = { ...process.env, RAILS_ENV: "test" };
  const trackedSchema = captureTrackedSchema(appDir);
  removeSqliteDatabase("test");
  rails(["db:prepare"], { env: testEnv });
  rails(["test"], { env: testEnv });
  requireTrackedSchemaUnchanged("todoapp", trackedSchema);
}

function rails(args, options = {}) {
  runStreaming("bundle", ["exec", "ruby", "bin/rails", ...args], {
    cwd: appDir,
    env: options.env ?? process.env,
  });
}

function productionSmoke() {
  ensureSupportedRuby();
  compileAndMaterialize();
  bundleInstall();
  runRailsTests();
  rails(["zeitwerk:check"], { env: { ...process.env, RAILS_ENV: "production", SECRET_KEY_BASE_DUMMY: "1" } });
  rails(["assets:precompile"], { env: { ...process.env, RAILS_ENV: "production", SECRET_KEY_BASE_DUMMY: "1" } });
  buildReleaseArchive();
  assertReleaseArchive();
  console.log(`[todoapp] Production smoke passed; release archive: ${relative(root, releaseArchive)}`);
}

async function watch() {
  // The watcher owns the compile servers: Ctrl-C, SIGTERM, SIGHUP and a normal
  // exit all stop them. A signal that arrives during the Ruby compile is handled
  // when that synchronous step returns.
  for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"]) {
    process.on(signal, () => {
      // First the servers: a client compile that is starting one holds its lock,
      // so `stop` waits for the new server and then finds it.
      stopCompileServers();
      clientCompileProcess?.kill();
      process.exit(signal === "SIGINT" ? 130 : 143);
    });
  }
  process.on("exit", () => {
    stopCompileServers();
    rmSync(dirname(dependencyDumpDir("server")), { force: true, recursive: true });
  });
  pruneOtherDependencyDumps();
  // The baseline comes before the initial build, so that an edit saved while
  // that build runs differs from it and gets its own rebuild.
  // Under `rake todoapp:dev` the `prepare` step took it and built both targets,
  // and the first poll finds every change since then. Without a usable snapshot
  // from it, the watcher cannot know what changed, so it builds.
  const handedOver = process.env.HXRUBY_WATCH_SKIP_INITIAL === "1" ? readBaseline(watchBaselinePath()) : null;
  let lastSnapshot = handedOver ?? snapshot();
  if (!handedOver) {
    await rebuild({ targets: watchTargets.map((target) => target.name), materialize: true });
  } else {
    // The dumps of the `prepare` step, in this session.
    for (const target of watchTargets) {
      recordCompile(target.name, true);
    }
  }
  // One poll is a `stat` walk of the watched roots. A rebuild starts on the
  // first poll after the debounce that sees no new change, so a single save
  // starts its rebuild 100-200 ms after the write (it was 200-400 ms with the
  // earlier 200 ms / 100 ms pair). A longer burst costs one extra rebuild.
  const intervalMs = watchMilliseconds("HXRUBY_WATCH_INTERVAL_MS", 100, false);
  const debounceMs = watchMilliseconds("HXRUBY_WATCH_DEBOUNCE_MS", 50, true);
  console.log(`[todoapp] Watching Haxe/RailsHx sources every ${intervalMs}ms with ${debounceMs}ms debounce. Use \`rake todoapp:dev\` to run Rails and this watcher together.`);

  let pending = null;
  let compiling = false;
  let deadline = 0;
  setInterval(async () => {
    const nextSnapshot = snapshot();
    const changes = diffSnapshots(lastSnapshot, nextSnapshot);
    if (changes.added.length + changes.changed.length + changes.removed.length > 0) {
      lastSnapshot = nextSnapshot;
      pending = mergeChanges(pending, changes);
      deadline = Date.now() + debounceMs;
      console.log("[todoapp] Change detected; waiting for the edit burst to settle.");
      // The next poll finds the new Haxe file, if a key changed.
      if (Object.values(changes).flat().some((path) => inside(path, localesDir))) updateTexts();
    }
    if (!pending || compiling || Date.now() < deadline) {
      return;
    }
    const plan = planRebuild(pending);
    pending = null;
    if (plan.targets.length === 0 && !plan.materialize) {
      console.log("[todoapp] No target reads the changed files; nothing to rebuild.");
      return;
    }
    compiling = true;
    const skipped = watchTargets.map((target) => target.name).filter((name) => !plan.targets.includes(name));
    if (plan.targets.length === 0) {
      console.log("[todoapp] Refreshing generated Rails files; no compile reads the change.");
    } else {
      console.log(`[todoapp] Recompiling ${plan.targets.join(", ")} and refreshing generated Rails files${skipped.length > 0 ? ` (${skipped.join(", ")} does not read the change)` : ""}.`);
    }
    try {
      await rebuild(plan);
    } catch (error) {
      console.error(error.stack ?? error.message ?? String(error));
    } finally {
      compiling = false;
    }
  }, intervalMs);
}

// Joins two `{ added, changed, removed }` lists of one edit burst.
function mergeChanges(pending, changes) {
  if (!pending) {
    return changes;
  }
  return {
    added: [...new Set([...pending.added, ...changes.added])],
    changed: [...new Set([...pending.changed, ...changes.changed])],
    removed: [...new Set([...pending.removed, ...changes.removed])],
  };
}

// Which targets an edit burst rebuilds, and whether the Rails app must be
// refreshed for a file that only the materializer reads.
function planRebuild(changes) {
  const copiedOnly = (path) => materializerInputs.some((directory) => inside(path, directory));
  const compiled = {
    added: changes.added.filter((path) => !copiedOnly(path)),
    changed: changes.changed.filter((path) => !copiedOnly(path)),
    removed: changes.removed.filter((path) => !copiedOnly(path)),
  };
  const targets = watchTargets
    .filter((target) => rebuildReason(compiled, { ...target, dependencies: target.unknown ? null : target.known }) !== null)
    .map((target) => target.name);
  const materialize = [...changes.added, ...changes.changed, ...changes.removed].some(copiedOnly);
  return { targets, materialize };
}

// After a compile of `name`: a success adds the files of its dump to the
// target's dependency set; a failure, or a success without a dump, makes the
// target rebuild for every change until a later compile succeeds.
function recordCompile(name, succeeded) {
  const target = watchTargets.find((candidate) => candidate.name === name);
  const dump = succeeded ? readDependencyDump(dependencyDumpDir(name), root) : null;
  if (!dump) {
    target.unknown = true;
    return;
  }
  target.known = target.known ? new Set([...target.known, ...dump]) : dump;
  target.unknown = false;
}

// A watcher killed with SIGKILL leaves its session's dumps. Only one watcher
// runs for the todoapp, so the dumps of every other session can go.
function pruneOtherDependencyDumps() {
  if (!existsSync(dependencyDumpRoot)) {
    return;
  }
  const own = dirname(dependencyDumpDir("server"));
  for (const entry of readdirSync(dependencyDumpRoot)) {
    if (join(dependencyDumpRoot, entry) !== own) {
      rmSync(join(dependencyDumpRoot, entry), { force: true, recursive: true });
    }
  }
}

// One watcher rebuild of the targets in `plan.targets`. The client compile runs
// beside the Ruby compile, so the wall time is the longer of the two plus the
// copy into the Rails app. A client-only rebuild copies only the client
// modules, so Rails does not reload its Ruby code. It prints one line with the
// targets, the total time and how they compiled.
async function rebuild(plan) {
  const started = Date.now();
  const buildServer = plan.targets.includes("server");
  const buildClient = plan.targets.includes("client");
  const client = buildClient ? startClientCompile() : null;
  const labels = [];
  let serverFailure = null;
  if (buildServer) {
    try {
      labels.push(compileHaxe());
    } catch (error) {
      serverFailure = error;
    }
    recordCompile("server", serverFailure === null);
  }
  const clientResult = client ? await client : null;
  if (clientResult) {
    recordCompile("client", clientResult.status === 0);
    writeCompilerWarnings(clientResult.output);
  }
  const clientFailure = clientResult && clientResult.status !== 0 ? new Error(`haxe build-client.hxml failed with status ${clientResult.status}`) : null;
  if (serverFailure && clientFailure) {
    console.error(clientFailure.message);
  }
  if (serverFailure || clientFailure) {
    throw serverFailure ?? clientFailure;
  }
  if (buildClient) {
    labels.push(clientResult.label);
    console.log("[todoapp] Haxe client JS compiled.");
  }
  if (buildServer || plan.materialize) {
    materializeRailsApp();
  } else {
    copyClientModuleGraph();
  }
  console.log(`[todoapp] Rails app materialized at ${relative(root, appDir)}`);
  const elapsed = Date.now() - started;
  if (plan.targets.length === 0) {
    console.log(`[todoapp] refreshed the Rails app in ${elapsed} ms (no compile)`);
  } else {
    console.log(`[todoapp] rebuilt ${plan.targets.join(", ")} in ${elapsed} ms (${compiledHow(plan.targets, labels)})`);
  }
}

// One label when the targets compiled the same way, otherwise one for each.
function compiledHow(targets, labels) {
  return new Set(labels).size === 1 ? labels[0] : targets.map((target, index) => `${target} ${labels[index]}`).join(", ");
}

function watchMilliseconds(name, fallback, allowZero) {
  const value = Number(process.env[name] ?? fallback);
  if (!Number.isFinite(value) || (allowZero ? value < 0 : value <= 0)) {
    throw new Error(`${name} must be a finite ${allowZero ? "non-negative" : "positive"} number of milliseconds.`);
  }
  return value;
}

// A Map of every watched file to its modification time and size.
function snapshot() {
  const entries = new Map();
  const roots = new Set(watchTargets.flatMap((target) => target.roots));
  for (const sourceRoot of roots) {
    collectSnapshot(sourceRoot, entries);
  }
  return entries;
}

function collectSnapshot(path, entries) {
  if (!existsSync(path)) {
    return;
  }
  const stat = statSync(path);
  if (stat.isDirectory()) {
    for (const entry of readdirSync(path)) {
      if (entry === ".git" || entry === "node_modules" || entry === ".generated") {
        continue;
      }
      collectSnapshot(join(path, entry), entries);
    }
    return;
  }
  if (!/\.(css|hx|hxml|rb|json|yml)$/.test(path)) {
    return;
  }
  entries.set(path, `${stat.mtimeMs}:${stat.size}`);
}

function ensureSupportedRuby() {
  const result = run("ruby", ["-e", "print RUBY_VERSION"], { allowFailure: true });
  if (result.status !== 0) {
    process.stderr.write(result.stderr);
    console.error("[todoapp] Ruby must be available on PATH.");
    process.exit(result.status ?? 1);
  }
  const version = result.stdout.trim();
  const current = version.split(".").slice(0, 2).map(Number);
  const minimum = supportMatrix.ruby.minimumVersion.split(".").map(Number);
  if (current.some(Number.isNaN) || current[0] < minimum[0] || (current[0] === minimum[0] && current[1] < minimum[1])) {
    console.error(`[todoapp] Production smoke requires Ruby >= ${supportMatrix.ruby.minimumVersion}; current Ruby is ${version}.`);
    process.exit(1);
  }
}

function buildReleaseArchive() {
  rmSync(releaseArchive, { force: true });
  mkdirSync(dirname(releaseArchive), { recursive: true });
  runStreaming("tar", ["-czf", releaseArchive, "-C", appDir, "."]);
}

function assertReleaseArchive() {
  const list = run("tar", ["-tzf", releaseArchive]).stdout.split("\n").filter(Boolean);
  for (const expected of [
    "./app/jobs/send_welcome_email_job.rb",
    "./app/mailers/user_mailer.rb",
    "./app/models/todo.rb",
    "./app/controllers/application_controller.rb",
    "./app/controllers/todos_controller.rb",
    "./app/views/todos/index.html.erb",
    "./app/views/user_mailer/welcome.html.erb",
    "./app/views/user_mailer/welcome.text.erb",
    "./app/views/layouts/application.html.erb",
    "./app/javascript/railshx/todo_client.js",
    "./app/javascript/railshx/client/TodoClient.js",
    "./app/javascript/railshx/rails/turbo/Turbo.js",
    "./db/migrate/20260101000000_create_todos.rb",
  ]) {
    if (!list.includes(expected)) {
      console.error(`[todoapp] Release archive missing generated file: ${expected}`);
      process.exit(1);
    }
  }
  if (!list.some((entry) => entry.startsWith("./public/assets/") && entry.includes("application"))) {
    console.error("[todoapp] Release archive missing precompiled application asset.");
    process.exit(1);
  }
  if (list.some((entry) => entry.startsWith("./app/haxe_gen/") || entry.includes("/app/haxe_gen/"))) {
    console.error("[todoapp] Release archive still contains legacy app/haxe_gen output.");
    process.exit(1);
  }
  const clientMap = precompiledClientSourceMap();
  if (!list.includes(`./public/assets/${clientMap}`)) {
    console.error(`[todoapp] Release archive missing the precompiled client source map public/assets/${clientMap}.`);
    process.exit(1);
  }
}

// Propshaft serves app/javascript, so it digests the client maps with the
// modules. Its compiler rewrites a trailing sourceMappingURL comment to the
// digested map path, and drops the comment when it cannot find the map. This
// checks the rewritten entry module, so a browser can load its map.
function precompiledClientSourceMap() {
  const assetsDir = join(appDir, "public", "assets");
  const manifestPath = join(assetsDir, ".manifest.json");
  if (!existsSync(manifestPath)) {
    console.error("[todoapp] Precompiled assets have no Propshaft .manifest.json.");
    process.exit(1);
  }
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  const digested = (logicalPath) => {
    const entry = manifest[logicalPath];
    return typeof entry === "string" ? entry : entry?.digested_path;
  };
  const js = digested("railshx/todo_client.js");
  const map = digested("railshx/todo_client.js.map");
  if (!js || !map) {
    console.error("[todoapp] Precompiled assets are missing railshx/todo_client.js or its source map.");
    process.exit(1);
  }
  const expectedComment = `//# sourceMappingURL=/assets/${map}`;
  if (!readFileSync(join(assetsDir, js), "utf8").trimEnd().endsWith(expectedComment) || !existsSync(join(assetsDir, map))) {
    console.error(`[todoapp] Precompiled public/assets/${js} does not end with ${expectedComment}, or the map is missing.`);
    process.exit(1);
  }
  return map;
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

function copyClientModuleGraph() {
  const entry = join(compiledClientDir, "_todo_client_tmp.js");
  if (!existsSync(entry)) {
    console.error("[todoapp] Haxe client output did not include _todo_client_tmp.js.");
    process.exit(1);
  }

  const targetRoot = writeTargetPath("app/javascript/railshx/.keep");
  rmSync(dirname(targetRoot), { force: true, recursive: true });
  copyTree(compiledClientDir, dirname(targetRoot));

  // build-client.hxml asks for source maps, so a missing entry map means the
  // define stopped working (haxe_ruby-5ef1.14): fail instead of shipping
  // modules without maps.
  const sourceMap = join(compiledClientDir, "_todo_client_tmp.js.map");
  if (!existsSync(sourceMap)) {
    console.error("[todoapp] Haxe client output did not include _todo_client_tmp.js.map; build-client.hxml must pass -D js-source-map.");
    process.exit(1);
  }

  // The entry is renamed, so its map is renamed too, and the trailing
  // sourceMappingURL comment must name the new map. Propshaft drops a comment
  // whose map it cannot find.
  const entryJs = readFileSync(entry, "utf8");
  const renamedEntryJs = entryJs.replace(/\/\/# sourceMappingURL=_todo_client_tmp\.js\.map(\s*)$/, "//# sourceMappingURL=todo_client.js.map$1");
  if (renamedEntryJs === entryJs) {
    console.error("[todoapp] Haxe client entry does not end with the expected sourceMappingURL=_todo_client_tmp.js.map comment.");
    process.exit(1);
  }
  writeFileSync(writeTargetPath("app/javascript/railshx/todo_client.js"), renamedEntryJs);
  copyFileSync(sourceMap, writeTargetPath("app/javascript/railshx/todo_client.js.map"));
  rmSync(writeTargetPath("app/javascript/railshx/_todo_client_tmp.js"), { force: true });
  rmSync(writeTargetPath("app/javascript/railshx/_todo_client_tmp.js.map"), { force: true });

  rewriteImportmapModuleImports();
  requireClientSourceMaps(dirname(targetRoot));
}

// Every copied module must keep a working map. The importmap rewrite above
// changes only import specifiers on their own lines, so the line mappings
// stay valid.
function requireClientSourceMaps(moduleRoot) {
  const problems = [
    ...sourceMapProblems(join(moduleRoot, "todo_client.js"), { haxeSource: "src/client/TodoClient.hx", embedsSources: true }),
    ...sourceMapProblems(join(moduleRoot, "client", "TodoClient.js"), { haxeSource: "src/client/TodoClient.hx", embedsSources: true }),
    ...collectJsFiles(moduleRoot).flatMap((file) => sourceMapProblems(file)),
  ];
  if (problems.length > 0) {
    console.error(`[todoapp] Client source maps are missing or broken:\n  ${problems.join("\n  ")}`);
    process.exit(1);
  }
}

// The todoapp uses the code that `hxruby:compile:client` runs in a shipped app,
// so its browser and production tests cover that code.
function rewriteImportmapModuleImports() {
  run("ruby", [
    "-I",
    join(root, "lib"),
    "-e",
    "require 'hxruby/importmap_imports'; HXRuby::ImportmapImports.rewrite_tree('app/javascript/railshx', 'railshx')",
  ], { cwd: appDir });
}

function collectJsFiles(path) {
  const files = [];
  if (!existsSync(path)) {
    return files;
  }
  for (const entry of readdirSync(path, { withFileTypes: true })) {
    const fullPath = join(path, entry.name);
    if (entry.isDirectory()) {
      files.push(...collectJsFiles(fullPath));
    } else if (entry.isFile() && entry.name.endsWith(".js")) {
      files.push(fullPath);
    }
  }
  return files;
}

function spliceRailsOwnedRouteSnippet() {
  const routesPath = writeTargetPath("config/routes.rb");
  const snippetPath = join(sourceDir, "rails", "config", "routes_rails_owned.rb");
  const routes = readFileSync(routesPath, "utf8");
  const snippet = readFileSync(snippetPath, "utf8").trimEnd();
  const insertionPoint = "\nend\n";

  if (!routes.includes(insertionPoint)) {
    console.error("[todoapp] Generated config/routes.rb did not have the expected Rails draw terminator.");
    process.exit(1);
  }

  // This is intentionally a materializer-only mixed-ownership seam for the
  // todoapp. Greenfield RailsHx routes still come from AppRoutes.hx; this
  // snippet models an existing Rails app route that remains Rails-owned but is
  // consumed from Haxe through the generated typed Routes.hx extern.
  writeFileSync(routesPath, routes.replace(insertionPoint, `\n${snippet}\nend\n`));
}

function writeFile(relativePath, content) {
  const fullPath = writeTargetPath(relativePath);
  writeFileSync(fullPath, content);
}

function writeTargetPath(relativePath) {
  const fullPath = join(appDir, relativePath);
  mkdirSync(dirname(fullPath), { recursive: true });
  return fullPath;
}

function run(commandName, args, options = {}) {
  const result = spawnSync(commandName, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    if (command === "watch") {
      const error = new Error(`${commandName} ${args.join(" ")} failed with status ${result.status ?? 1}`);
      error.status = result.status ?? 1;
      throw error;
    }
    process.exit(result.status ?? 1);
  }
  return result;
}

function runStreaming(commandName, args, options = {}) {
  const result = spawnSync(commandName, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    stdio: "inherit",
  });
  if (result.status !== 0) {
    process.exit(result.status ?? 1);
  }
}

function printReady() {
  console.log("");
  console.log("[todoapp] Ready.");
  console.log(`[todoapp] Run: rake todoapp:start`);
  console.log(`[todoapp] Visit: http://${bind}:${port}/`);
  console.log("[todoapp] Development mode: rake todoapp:dev");
}

function usage() {
  console.log(`Usage: node scripts/rails/todoapp.js <command>

Commands:
  compile   Compile Haxe/HHX and refresh generated Rails files.
  prepare   Compile, bundle, prepare the SQLite DB, and seed demo data.
  server    Start Rails at http://${bind}:${port}/.
  watch     Build once, then debounce Haxe/HHX rebuilds when sources change.
            Each target compiles through a managed haxe --wait server.
  stop-server
            Stop the watcher's compile servers if they are still running.
  test      Compile, materialize, and run the Rails test suite.
  production-smoke
           Compile, test, zeitwerk-check, precompile assets, and archive.

Environment:
  PORT=3001 BIND=0.0.0.0 HXRUBY_WATCH_INTERVAL_MS=250 HXRUBY_WATCH_DEBOUNCE_MS=100 rake todoapp:dev
  HXRUBY_NO_SERVER=1 keeps every watcher compile a direct haxe run.
`);
}

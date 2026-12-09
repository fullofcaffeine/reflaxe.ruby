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
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { requireRailsRanTests } = require("./lib/rails-test-evidence");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "scaffold_cli");
const runtimeDir = join(root, "test", ".generated", "scaffold_cli_runtime");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";

rmSync(outputDir, { force: true, recursive: true });

run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String,isCompleted:Bool",
  "--validate",
  "title",
  "--controller",
  "--output",
  outputDir,
]);

run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String,isCompleted:Bool",
  "--validate",
  "title",
  "--controller",
  "--output",
  outputDir,
]);

for (const file of [
  "src_haxe/models/Todo.hx",
  "src_haxe/migrations/CreateTodos.hx",
  "src_haxe/controllers/TodosController.hx",
  "src_haxe/views/todos/IndexView.hx",
  "src_haxe/views/todos/CreateView.hx",
  "src_haxe/routes/AppRoutes.hx",
  "src_haxe/routes/Routes.hx",
  "test_haxe/models/TodoHaxeTest.hx",
  "src_haxe/Main.hx",
  "build.hxml",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    console.error(`Scaffold output missing ${fullPath}`);
    process.exit(1);
  }
}

assertIncludes("src_haxe/models/Todo.hx", [
  '@:railsModel("todos")',
  "class Todo extends rails.active_record.Base<Todo>",
  "@:railsColumn public var title:String;",
  "@:validates({presence: true})",
]);
assertIncludes("src_haxe/migrations/CreateTodos.hx", [
  "import rails.migration.Migration;",
  "@:railsMigration({",
  'timestamp: "20260101000000"',
  'className: "CreateTodos"',
  'models: ["models.Todo"]',
  "class CreateTodos extends Migration",
]);
assertIncludes("src_haxe/controllers/TodosController.hx", [
  "class TodosController extends rails.action_controller.Base",
  "static final lifecycle = [];",
  "typedef IndexLocals = {",
  "var todos:Array<Todo>;",
  "ViewMacro.renderTemplate(this, (Template.of(IndexView) : Template<IndexLocals>), {title: \"TodosController#index\", todos: todos})",
  "ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.title, Todo.f.isCompleted])",
  'redirectToOptions({action: "index"})',
]);
assertIncludes("src_haxe/views/todos/IndexView.hx", [
  "import controllers.TodosController.IndexLocals;",
  '@:railsTemplate("controllers/todos/index")',
  '@:railsTemplateAst("render")',
  "This scaffold view receives typed Todo records from the controller.",
  "<for ${todo in locals.todos}>",
  "<li>${todo.title}</li>",
]);
assertIncludes("src_haxe/routes/AppRoutes.hx", [
  "@:railsRoutes",
  "resources(Todo, TodosController, {only: [index, create]});",
]);
assertIncludes("src_haxe/routes/Routes.hx", [
  '@:native("self")',
  "Generated route helpers will be written here.",
]);
assertIncludes("test_haxe/models/TodoHaxeTest.hx", [
  '@:railsTest("models/todo_haxe_test")',
  "class TodoHaxeTest extends ModelTestCase",
  "@:railsTests",
  'test("generated model relation is typed", () -> {',
  "notNil(Todo.all());",
]);
assertIncludes("src_haxe/Main.hx", [
  "import test_haxe.models.TodoHaxeTest;",
  "var modelTest:Class<TodoHaxeTest> = null;",
]);
assertIncludes("build.hxml", [
  "-cp src_haxe",
  "-cp .",
]);
if (!compileWithFirstAvailableReflaxe(join(outputDir, "ruby"))) {
  console.error("Unable to compile scaffolded Haxe project through Reflaxe.");
  process.exit(1);
}

const hotwireScaffoldDir = join(root, "test", ".generated", "scaffold_cli_hotwire");
rmSync(hotwireScaffoldDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String,isCompleted:Bool",
  "--controller",
  "--hotwire",
  "--output",
  hotwireScaffoldDir,
]);
for (const file of [
  "src_haxe/shared/TodoHotwireHooks.hx",
  "src_haxe/shared/TodoHotwireContract.hx",
  "src_haxe/views/todos/TodoRowView.hx",
  "src_haxe/tools/ExportTodoHotwireHooks.hx",
  "test_haxe/controllers/TodoHotwireHaxeTest.hx",
  "hotwire-hooks.hxml",
]) {
  if (!existsSync(join(hotwireScaffoldDir, file))) {
    console.error(`--hotwire scaffold output missing ${file}`);
    process.exit(1);
  }
}
assertIncludesFrom(hotwireScaffoldDir, "src_haxe/shared/TodoHotwireHooks.hx", [
  "@:hotwireHooks",
  'static final stream:TodoHotwireStream = "todos";',
  'static final target:TodoHotwireDomId = "todos_list";',
  'static final ready:TodoHotwireSelector = "turbo-cable-stream-source[connected]";',
]);
assertIncludesFrom(hotwireScaffoldDir, "src_haxe/shared/TodoHotwireContract.hx", [
  "@:hotwireContract",
  "static final stream = TodoHotwireHooks.streamName();",
  "static final row:Template<TodoRowLocals> = Template.of(TodoRowView);",
  "TurboStreams.broadcastPrependTo(streamName(), streamTarget(), rowTemplate(), rowLocals(todo));",
]);
assertIncludesFrom(hotwireScaffoldDir, "src_haxe/views/todos/IndexView.hx", [
  "@:railsDomTargets(TodoHotwireHooks.targetId())",
  "<turbo_stream_from stream=${TodoHotwireContract.streamName()} />",
  "<ul id=${TodoHotwireHooks.targetId()}>",
  "<partial template=${TodoHotwireContract.rowTemplate()} locals=${TodoHotwireContract.rowLocals(todo)} />",
]);
assertIncludesFrom(hotwireScaffoldDir, "test_haxe/controllers/TodoHotwireHaxeTest.hx", [
  "import rails.test.ActionCableAssert.assertBroadcasts;",
  "assertBroadcasts(TodoHotwireContract.streamName(), 1, () -> {",
  "TurboStreams.broadcastRemoveTo(TodoHotwireContract.streamName(), TodoHotwireContract.streamTarget());",
]);
assertIncludesFrom(hotwireScaffoldDir, "hotwire-hooks.hxml", [
  "-lib railshx.client",
  "--run tools.ExportTodoHotwireHooks",
]);
const hotwireManifest = JSON.parse(readFileSync(join(hotwireScaffoldDir, ".railshx", "manifest.json"), "utf8"));
for (const [output, kind] of [
  ["src_haxe/shared/TodoHotwireHooks.hx", "haxe_source"],
  ["src_haxe/shared/TodoHotwireContract.hx", "haxe_source"],
  ["src_haxe/views/todos/TodoRowView.hx", "haxe_source"],
  ["src_haxe/tools/ExportTodoHotwireHooks.hx", "haxe_source"],
  ["test_haxe/controllers/TodoHotwireHaxeTest.hx", "haxe_test_source"],
  ["hotwire-hooks.hxml", "haxe_build"],
]) {
  const entry = hotwireManifest.outputs.find((candidate) => candidate.output === output);
  if (!entry || entry.kind !== kind || entry.source !== "hxruby:scaffold" || !entry.sha256) {
    console.error(`Hotwire scaffold manifest missing expected ${output} ${kind} entry.`);
    process.exit(1);
  }
}
if (!compileWithFirstAvailableReflaxe(join(hotwireScaffoldDir, "ruby"), { projectDir: hotwireScaffoldDir })) {
  console.error("Unable to compile the typed Hotwire scaffold through Reflaxe.");
  process.exit(1);
}
assertIncludesFrom(hotwireScaffoldDir, "ruby/app/controllers/todos_controller.rb", [
  "if todo.persisted?()",
  'Turbo::StreamsChannel.broadcast_prepend_to("todos", target: "todos_list", partial: "todos/todo", locals: {todo: todo})',
]);
assertIncludesFrom(hotwireScaffoldDir, "ruby/app/views/controllers/todos/index.html.erb", [
  '<%= turbo_stream_from "todos" %>',
  '<ul id="todos_list">',
  '<%= render partial: "todos/todo", locals: {todo: todo} %>',
]);
// Text contract only: the runtime app of this lane has no turbo-rails, so
// Rails does not run the generated broadcast test. Rails runs the same
// `assert_broadcasts` lowering in the todoapp (test:rails-integration).
assertIncludesFrom(hotwireScaffoldDir, "ruby/test/generated/controllers/todo_hotwire_haxe_test.rb", [
  "include ActionCable::TestHelper",
  'assert_broadcasts("todos", 1) { Turbo::StreamsChannel.broadcast_remove_to("todos", target: "todos_list") }',
]);
run("haxe", ["hotwire-hooks.hxml"], { cwd: hotwireScaffoldDir });
assertIncludesFrom(hotwireScaffoldDir, "test/e2e/todo_hotwire_hooks.ts", [
  'stream: "todos"',
  'target: "#todos_list"',
  'ready: "turbo-cable-stream-source[connected]"',
]);
run("haxe", ["hotwire-hooks.hxml"], { cwd: hotwireScaffoldDir });
writeFileSync(join(hotwireScaffoldDir, "test", "e2e", "todo_hotwire_hooks.ts"), "// app-owned Playwright module\n");
const exportCollision = run("haxe", ["hotwire-hooks.hxml"], { cwd: hotwireScaffoldDir, allowFailure: true });
if (
  exportCollision.status === 0 ||
  !exportCollision.stderr.includes("Refusing to overwrite non-RailsHx-owned Hotwire hook export")
) {
  process.stdout.write(exportCollision.stdout);
  process.stderr.write(exportCollision.stderr);
  console.error("Hotwire hook exporter did not protect an app-owned TypeScript module.");
  process.exit(1);
}

for (const [label, args, diagnostic] of [
  ["controller", ["--model", "Todo", "--hotwire"], "--hotwire requires --controller"],
  [
    "rspec",
    ["--model", "Todo", "--controller", "--hotwire", "--test-adapter", "rspec"],
    "--hotwire generated broadcast tests currently require --test-adapter minitest",
  ],
]) {
  const invalidDir = join(root, "test", ".generated", `scaffold_cli_hotwire_invalid_${label}`);
  rmSync(invalidDir, { force: true, recursive: true });
  const invalid = run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "scaffold.rb"),
    ...args,
    "--output",
    invalidDir,
  ], { allowFailure: true });
  if (invalid.status === 0 || !invalid.stderr.includes(diagnostic)) {
    process.stdout.write(invalid.stdout);
    process.stderr.write(invalid.stderr);
    console.error(`--hotwire scaffold did not fail closed for ${label}.`);
    process.exit(1);
  }
}

const rspecHotwireNoTestsDir = join(root, "test", ".generated", "scaffold_cli_hotwire_rspec_no_tests");
rmSync(rspecHotwireNoTestsDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Comment",
  "--fields",
  "body:String",
  "--controller",
  "--hotwire",
  "--test-adapter",
  "rspec",
  "--skip-tests",
  "--output",
  rspecHotwireNoTestsDir,
]);
if (!existsSync(join(rspecHotwireNoTestsDir, "src_haxe", "shared", "CommentHotwireContract.hx"))) {
  console.error("--hotwire --skip-tests should retain the typed runtime contract.");
  process.exit(1);
}
if (existsSync(join(rspecHotwireNoTestsDir, "test_haxe"))) {
  console.error("--hotwire --skip-tests should not emit an unverified RSpec broadcast assertion.");
  process.exit(1);
}
if (!compileWithFirstAvailableReflaxe(join(rspecHotwireNoTestsDir, "ruby"), { projectDir: rspecHotwireNoTestsDir })) {
  console.error("Unable to compile --hotwire --skip-tests scaffold.");
  process.exit(1);
}

const rspecScaffoldDir = join(root, "test", ".generated", "scaffold_cli_rspec");
rmSync(rspecScaffoldDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Comment",
  "--fields",
  "body:String",
  "--test-adapter",
  "rspec",
  "--output",
  rspecScaffoldDir,
]);
assertIncludesFrom(rspecScaffoldDir, "test_haxe/models/CommentHaxeSpec.hx", [
  '@:railsTestAdapter("rails.rspec")',
  '@:railsTest("models/comment_haxe_spec")',
  "class CommentHaxeSpec extends ModelTestCase",
  "notNil(Comment.all());",
]);
assertIncludesFrom(rspecScaffoldDir, "src_haxe/Main.hx", [
  "import test_haxe.models.CommentHaxeSpec;",
  "var modelTest:Class<CommentHaxeSpec> = null;",
]);
if (!compileWithFirstAvailableReflaxe(join(rspecScaffoldDir, "ruby"), { projectDir: rspecScaffoldDir })) {
  console.error("Unable to compile RSpec scaffolded Haxe project through Reflaxe.");
  process.exit(1);
}
// Text contract only: no lane has an rspec-rails bundle, so no process runs a
// generated RSpec file. The Minitest scaffold test below is the one that Rails
// runs.
assertIncludesFrom(rspecScaffoldDir, "ruby/spec/generated/models/comment_haxe_spec.rb", [
  "# Generated by RailsHx from @:railsTest.",
  'RSpec.describe "CommentHaxeSpec", type: :model do',
  'it "generated model relation is typed" do',
  "expect(Comment.all()).not_to be_nil",
]);

const manifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
for (const [output, kind] of [
  ["src_haxe/models/Todo.hx", "haxe_source"],
  ["src_haxe/migrations/CreateTodos.hx", "haxe_migration_source"],
  ["src_haxe/routes/AppRoutes.hx", "haxe_source"],
  ["src_haxe/routes/Routes.hx", "haxe_source"],
  ["test_haxe/models/TodoHaxeTest.hx", "haxe_test_source"],
  ["build.hxml", "haxe_build"],
]) {
  const entry = manifest.outputs.find((candidate) => candidate.output === output);
  if (!entry || entry.kind !== kind || entry.source !== "hxruby:scaffold" || !entry.sha256) {
    console.error(`Scaffold manifest missing expected ${output} ${kind} entry.`);
    process.exit(1);
  }
}

const railsRoutesDir = join(root, "test", ".generated", "scaffold_cli_rails_routes");
rmSync(railsRoutesDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String",
  "--controller",
  "--routes",
  "rails",
  "--output",
  railsRoutesDir,
]);
const railsRoutesExtern = readFileSync(join(railsRoutesDir, "src_haxe", "routes", "Routes.hx"), "utf8");
if (!railsRoutesExtern.includes("public static function todosPath():String;")) {
  console.error("--routes=rails did not preserve Rails-owned helper extern generation.");
  process.exit(1);
}
const railsRoutesController = readFileSync(join(railsRoutesDir, "src_haxe", "controllers", "TodosController.hx"), "utf8");
if (!railsRoutesController.includes("redirectTo(Routes.todosPath())")) {
  console.error("--routes=rails controller did not use generated route helper extern.");
  process.exit(1);
}

const snippetRoutesDir = join(root, "test", ".generated", "scaffold_cli_snippet_routes");
rmSync(snippetRoutesDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String",
  "--controller",
  "--routes",
  "snippet",
  "--output",
  snippetRoutesDir,
]);
if (existsSync(join(snippetRoutesDir, "src_haxe", "routes", "AppRoutes.hx"))) {
  console.error("--routes=snippet should not create a Haxe-owned AppRoutes source.");
  process.exit(1);
}
if (!existsSync(join(snippetRoutesDir, "docs", "railshx", "routes_snippet.md"))) {
  console.error("--routes=snippet did not write reviewable route instructions.");
  process.exit(1);
}

const noRoutesDir = join(root, "test", ".generated", "scaffold_cli_no_routes");
rmSync(noRoutesDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String",
  "--controller",
  "--routes",
  "none",
  "--output",
  noRoutesDir,
]);
if (existsSync(join(noRoutesDir, "src_haxe", "routes"))) {
  console.error("--routes=none should leave route files untouched.");
  process.exit(1);
}

const noTestsDir = join(root, "test", ".generated", "scaffold_cli_no_tests");
rmSync(noTestsDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String",
  "--skip-tests",
  "--output",
  noTestsDir,
]);
if (existsSync(join(noTestsDir, "test_haxe"))) {
  console.error("--skip-tests should not create Haxe-authored test sources.");
  process.exit(1);
}
if (readFileSync(join(noTestsDir, "build.hxml"), "utf8").includes("-cp .")) {
  console.error("--skip-tests should not add the app root classpath to build.hxml.");
  process.exit(1);
}

const collisionDir = join(root, "test", ".generated", "scaffold_cli_collision");
rmSync(collisionDir, { force: true, recursive: true });
run("ruby", [
  "-e",
  `require 'fileutils'; FileUtils.mkdir_p(${JSON.stringify(join(collisionDir, "src_haxe", "models"))}); File.write(${JSON.stringify(join(collisionDir, "src_haxe", "models", "Todo.hx"))}, "// hand-written model\\n")`,
]);
const collision = run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "scaffold.rb"),
  "--model",
  "Todo",
  "--fields",
  "title:String",
  "--output",
  collisionDir,
], { allowFailure: true });
if (collision.status === 0 || !collision.stderr.includes("Refusing to overwrite non-RailsHx-owned file")) {
  process.stdout.write(collision.stdout);
  process.stderr.write(collision.stderr);
  console.error("Scaffold generator did not protect a non-owned Haxe model.");
  process.exit(1);
}

const compilerCollisionOutput = join(root, "test", ".generated", "scaffold_cli_compiler_collision");
rmSync(compilerCollisionOutput, { force: true, recursive: true });
run("ruby", [
  "-e",
  `require 'fileutils'; FileUtils.mkdir_p(${JSON.stringify(join(compilerCollisionOutput, "db", "migrate"))}); File.write(${JSON.stringify(join(compilerCollisionOutput, "db", "migrate", "20260101000000_create_todos.rb"))}, "# hand-written migration\\n")`,
]);
const compilerCollision = compileWithFirstAvailableReflaxe(compilerCollisionOutput, { allowFailure: true });
if (!compilerCollision || compilerCollision.status === 0 || !compilerCollision.stderr.includes("RailsHx refuses to overwrite non-owned Rails artifact db/migrate/20260101000000_create_todos.rb")) {
  if (compilerCollision) {
    process.stdout.write(compilerCollision.stdout);
    process.stderr.write(compilerCollision.stderr);
  }
  console.error("Compiler did not protect a non-owned generated migration path.");
  process.exit(1);
}

assertIncludes("ruby/db/migrate/20260101000000_create_todos.rb", [
  "# Generated by RailsHx from @:railsMigration.",
  "class CreateTodos < ActiveRecord::Migration[7.1]",
  "create_table :todos do |t|",
  "t.string :title",
  "t.boolean :is_completed",
]);
assertIncludes("ruby/app/controllers/todos_controller.rb", [
  "todos = Todo.all().to_a()",
  'self.render(template: "controllers/todos/index", locals: {title: "TodosController#index", todos: todos})',
  'self.params().require("todo").permit([:title, :is_completed])',
]);
assertIncludes("ruby/app/views/controllers/todos/index.html.erb", [
  "<% todos.each do |todo| %>",
  "<%= todo.title %>",
]);
assertIncludes("ruby/test/generated/models/todo_haxe_test.rb", [
  "# Generated by RailsHx from @:railsTest.",
  'test "generated model relation is typed" do',
  "assert_not_nil(Todo.all())",
]);

// This is a seam smoke, not a broad Rails behavior test: it verifies that
// Rails can boot the scaffold artifacts, migrate them, render generated HHX
// output, and run the generated Rails/Minitest files.
materializeRuntimeScaffold();
syntaxCheckRuntime([
  "app/controllers/application_controller.rb",
  "app/controllers/todos_controller.rb",
  "app/models/todo.rb",
  "bin/rails",
  "config/routes.rb",
  "db/migrate/20260101000000_create_todos.rb",
  "test/generated/models/todo_haxe_test.rb",
  "test/controllers/todos_controller_test.rb",
]);
const railsProbe = run("bundle", ["exec", "ruby", "-e", "require 'rails'; puts Rails.version"], {
  cwd: runtimeDir,
  allowFailure: true,
});
if (railsProbe.status !== 0) {
  if (requireRails) {
    process.stdout.write("[scaffold-cli] Rails gems missing; running bundle install because REQUIRE_RAILS=1.\n");
    run("bundle", ["install"], { cwd: runtimeDir });
  } else {
    process.stdout.write("[scaffold-cli] Skipped scaffold Rails runtime test; Rails gems are unavailable.\n");
    process.stdout.write("[scaffold-cli] Set REQUIRE_RAILS=1 to make this lane mandatory.\n");
  }
}
if (railsProbe.status === 0 || requireRails) {
  run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"], {
    cwd: runtimeDir,
    env: { ...process.env, RAILS_ENV: "test" },
  });
  // `-v` prints one line for each test. Every test of the app must have one,
  // and the scaffold's Haxe-authored model test must be in the app (see
  // lib/rails-test-evidence.js).
  const scaffoldTests = run("bundle", ["exec", "ruby", "bin/rails", "test", "-v"], {
    cwd: runtimeDir,
    allowFailure: true,
    env: { ...process.env, RAILS_ENV: "test" },
  });
  requireRailsRanTests({
    label: "scaffold-cli",
    appDir: runtimeDir,
    requiredFiles: ["test/generated/models/todo_haxe_test.rb"],
    output: `${scaffoldTests.stdout}${scaffoldTests.stderr}`,
  });
}

function assertIncludes(relativeFile, expectedLines) {
  assertIncludesFrom(outputDir, relativeFile, expectedLines);
}

function assertIncludesFrom(baseDir, relativeFile, expectedLines) {
  const content = readFileSync(join(baseDir, relativeFile), "utf8");
  for (const expected of expectedLines) {
    if (!content.includes(expected)) {
      console.error(`${relativeFile} missing expected line: ${expected}`);
      process.exit(1);
    }
  }
}

function materializeRuntimeScaffold() {
  rmSync(runtimeDir, { force: true, recursive: true });
  copyTree(join(outputDir, "ruby", "app"), join(runtimeDir, "app"));
  copyTree(join(outputDir, "ruby", "config"), join(runtimeDir, "config"));
  copyTree(join(outputDir, "ruby", "db", "migrate"), join(runtimeDir, "db", "migrate"));
  copyTree(join(outputDir, "ruby", "test"), join(runtimeDir, "test"));

  writeRuntimeFile("Gemfile", `source "https://rubygems.org"

gem "rails", ">= 7.0"
gem "sqlite3", "~> 2.10", ">= 2.10.2"
`);

  writeRuntimeFile("config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);

  writeRuntimeFile("Rakefile", `require_relative "config/application"

Rails.application.load_tasks
`);

  writeRuntimeFile("config/application.rb", `require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"

module HXRubyScaffoldRuntime
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.action_controller.allow_forgery_protection = false
  end
end
`);

  writeRuntimeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  writeRuntimeFile("bin/rails", `#!/usr/bin/env ruby
APP_PATH = File.expand_path("../config/application", __dir__)
require_relative "../config/boot"
require "rails/commands"
`);

  writeRuntimeFile("config/database.yml", `test:
  adapter: sqlite3
  database: db/test.sqlite3
`);

  writeRuntimeFile("app/models/application_record.rb", `class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end
`);

  writeRuntimeFile("app/controllers/application_controller.rb", `class ApplicationController < ActionController::Base
end
`);

  writeRuntimeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

ActiveRecord::Migration.maintain_test_schema!
`);

  writeRuntimeFile("test/controllers/todos_controller_test.rb", `require "test_helper"

class TodosControllerTest < ActionDispatch::IntegrationTest
  test "renders generated HHX index" do
    Todo.create!(title: "Typed scaffold", is_completed: false)

    get "/todos"

    assert_response :success
    assert_includes @response.body, "Typed scaffold"
  end

  test "creates through generated strong params" do
    assert_difference("Todo.count", 1) do
      post "/todos", params: {todo: {title: "Runtime create", is_completed: "0"}}
    end

    assert_response :redirect
  end
end
`);
}

function syntaxCheckRuntime(relativeFiles) {
  for (const relativeFile of relativeFiles) {
    run("ruby", ["-c", join(runtimeDir, relativeFile)]);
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

function writeRuntimeFile(relativePath, content) {
  const fullPath = join(runtimeDir, relativePath);
  mkdirSync(dirname(fullPath), { recursive: true });
  writeFileSync(fullPath, content);
}

function compileWithFirstAvailableReflaxe(rubyOutput, options = {}) {
  const projectDir = options.projectDir ?? outputDir;
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    const result = run("haxe", [
      "-D",
      `ruby_output=${rubyOutput}`,
      "-D",
      "reflaxe_runtime",
      "-D",
      "reflaxe_ruby_rails",
      "-cp",
      join(root, "src"),
      "-cp",
      join(projectDir, "src_haxe"),
      ...(existsSync(join(projectDir, "test_haxe")) ? ["-cp", projectDir] : []),
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      "Main",
    ], { allowFailure: true });
    if (result.status === 0 || options.allowFailure) {
      return result;
    }
    reportHaxeFailure(result);
  }
  return null;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

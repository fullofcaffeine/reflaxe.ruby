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
const { createHash } = require("node:crypto");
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
  // The checks below name the compiled migration file, so this lane gives the
  // version. Without the option each scaffold gets a new one (see
  // expectUniqueMigrationVersions).
  "--timestamp",
  "20260101000000",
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
  // The checks below name the compiled migration file, so this lane gives the
  // version. Without the option each scaffold gets a new one (see
  // expectUniqueMigrationVersions).
  "--timestamp",
  "20260101000000",
  "--output",
  outputDir,
]);

for (const file of [
  "src_haxe/models/Todo.hx",
  "src_haxe/migrations/CreateTodos.hx",
  "src_haxe/controllers/TodosController.hx",
  "src_haxe/views/todos/IndexView.hx",
  "src_haxe/views/todos/ShowView.hx",
  "src_haxe/views/todos/NewView.hx",
  "src_haxe/views/todos/EditView.hx",
  "src_haxe/views/todos/FormView.hx",
  "src_haxe/views/todos/TodoView.hx",
  "src_haxe/routes/AppRoutes.hx",
  "src_haxe/routes/Routes.hx",
  "test_haxe/models/TodoHaxeTest.hx",
  "test_haxe/controllers/TodosControllerHaxeTest.hx",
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
  "@:railsColumn({primaryKey: true}) public var id:Int;",
  "@:validates({presence: true})\n\t@:railsColumn public var title:String;",
]);
assertIncludes("src_haxe/migrations/CreateTodos.hx", [
  "import rails.migration.Migration;",
  "@:railsMigration({",
  'timestamp: "20260101000000"',
  // Explicit columns: with `models: ["models.Todo"]` the table would follow
  // each later change of the model.
  'knownModels: ["models.Todo"]',
  'Column("title", StringColumn({nullable: false})),',
  "class CreateTodos extends Migration",
]);
assertIncludes("src_haxe/controllers/TodosController.hx", [
  "class TodosController extends rails.action_controller.Base",
  "renderView(IndexView, {todos: Todo.all().toArray()});",
  "renderView(NewView, {todo: Todo.build({})});",
  "var todo = Todo.build(todoParams());",
  "renderView(NewView, {todo: todo}, {status: Status.unprocessableEntity});",
  "renderView(EditView, {todo: todo}, {status: Status.unprocessableEntity});",
  'redirectToLocation(Routes.todosPath(), {notice: "Todo was successfully destroyed.", status: Status.seeOther});',
  "return permit(Todo, [title, isCompleted]);",
]);
assertIncludes("src_haxe/views/todos/IndexView.hx", [
  '@:railsTemplate("controllers/todos/index")',
  "public static function render(todos:Array<Todo>):HtmlNode",
  "<for ${todo in todos}>",
  "<partial template=${TodoView} locals=${{todo: todo}} />",
]);
assertIncludes("src_haxe/views/todos/FormView.hx", [
  '@:railsTemplate("controllers/todos/_form")',
  "<form_with model=${todo} url=${todo.persisted() ? Routes.todoPath(todo.id) : Routes.todosPath()}>",
  "<text_field name=${Todo.f.title} />",
  "<check_box name=${Todo.f.isCompleted} />",
]);
assertIncludes("src_haxe/routes/AppRoutes.hx", [
  "@:railsRoutes",
  "resources(Todo, TodosController);",
]);
assertIncludes("src_haxe/routes/Routes.hx", [
  '@:native("self")',
  '@:railsRoutePath("/todos/:id/edit")',
  "public static function editTodoPath(id:RouteParam):String;",
]);
assertIncludes("test_haxe/models/TodoHaxeTest.hx", [
  '@:railsTest("models/todo_haxe_test")',
  "class TodoHaxeTest extends ModelTestCase",
  "@:railsTests",
  'test("title is required", () -> {',
  "falsy(Todo.build({}).valid());",
]);
assertIncludes("build.hxml", [
  "-cp src_haxe",
  "-cp .",
  '--macro reflaxe.ruby.AppSources.include("src_haxe", ["client", "tools"])',
  '--macro include("test_haxe")',
]);
if (!compileWithFirstAvailableReflaxe(join(outputDir, "ruby"))) {
  console.error("Unable to compile scaffolded Haxe project through Reflaxe.");
  process.exit(1);
}

// The Rails spellings of the types, with every type that a form can send.
for (const flags of [[], ["--hotwire"]]) {
  const typesDir = join(root, "test", ".generated", "scaffold_cli_types");
  rmSync(typesDir, { force: true, recursive: true });
  run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "scaffold.rb"),
    "--model",
    "Event",
    "--fields",
    "name:string!,body:text,count:integer,total:bigint,ratio:float,price:decimal{10,2},open:boolean,heldOn:date,startsAt:datetime,opensAt:time,settings:json,subject:references{polymorphic}",
    "--validate",
    "name",
    "--controller",
    ...flags,
    "--output",
    typesDir,
  ]);
  if (!compileWithFirstAvailableReflaxe(join(typesDir, "ruby"), { projectDir: typesDir })) {
    console.error(`Unable to compile a scaffold with every field type ${flags.join(" ")}.`);
    process.exit(1);
  }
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
  "<div id=${TodoHotwireHooks.targetId()}>",
  "<partial template=${TodoHotwireContract.rowTemplate()} locals=${TodoHotwireContract.rowLocals(todo)} />",
]);
assertIncludesFrom(hotwireScaffoldDir, "test_haxe/controllers/TodoHotwireHaxeTest.hx", [
  "import rails.test.ActionCableAssert.assertBroadcasts;",
  "assertBroadcasts(TodoHotwireContract.streamName(), 1, () -> {",
  "TurboStreams.broadcastRemoveTo(TodoHotwireContract.streamName(), TodoHotwireContract.streamTarget());",
]);
assertIncludesFrom(hotwireScaffoldDir, "hotwire-hooks.hxml", [
  "-lib railshx.client",
  "--main tools.ExportTodoHotwireHooks",
  "--interp",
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
  "if todo.save()\n      Turbo::StreamsChannel.broadcast_prepend_to",
  'Turbo::StreamsChannel.broadcast_prepend_to("todos", target: "todos_list", partial: "todos/todo", locals: {todo: todo})',
]);
assertIncludesFrom(hotwireScaffoldDir, "ruby/app/views/controllers/todos/index.html.erb", [
  '<%= turbo_stream_from "todos" %>',
  '<div id="todos_list">',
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
  ["controller", ["--model", "Todo", "--fields", "title:string", "--skip-controller", "--hotwire"], "--hotwire requires --controller"],
  [
    "rspec",
    ["--model", "Todo", "--fields", "title:string", "--controller", "--hotwire", "--test-adapter", "rspec"],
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
  "falsy(Comment.build({}).valid());",
]);
if (!compileWithFirstAvailableReflaxe(join(rspecScaffoldDir, "ruby"), { projectDir: rspecScaffoldDir })) {
  console.error("Unable to compile RSpec scaffolded Haxe project through Reflaxe.");
  process.exit(1);
}
// The RSpec app below runs this spec (expectRspecScaffoldRuns).
assertIncludesFrom(rspecScaffoldDir, "ruby/spec/generated/models/comment_haxe_spec.rb", [
  "# Generated by RailsHx from @:railsTest.",
  'RSpec.describe "CommentHaxeSpec", type: :model do',
  'it "body is required" do',
]);

// The specs of examples/rails_test_adapters contain every expectation that
// the RSpec adapter emits, and the request-spec shape; the scaffold spec has
// one. The two
// runtime apps below run its output: the specs in the RSpec app, the Minitest
// file in the Minitest app. `npm run test:snapshots` owns the text.
const adapterExampleDir = join(root, "examples", "rails_test_adapters");
const adapterExampleOutput = join(root, "test", ".generated", "scaffold_cli_test_adapters_example");
rmSync(adapterExampleOutput, { force: true, recursive: true });
if (!compileWithFirstAvailableReflaxe(adapterExampleOutput, { classPaths: [adapterExampleDir] })) {
  console.error("Unable to compile examples/rails_test_adapters through Reflaxe.");
  process.exit(1);
}
const adapterExampleTest = "test/generated/models/adapter_model_haxe_test.rb";
const adapterExampleSpecs = [
  "spec/generated/models/adapter_model_haxe_spec.rb",
  "spec/generated/controllers/adapter_request_haxe_spec.rb",
];

const manifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
for (const [output, kind] of [
  ["src_haxe/models/Todo.hx", "haxe_source"],
  ["src_haxe/migrations/CreateTodos.hx", "haxe_migration_source"],
  ["src_haxe/controllers/TodosController.hx", "haxe_controller_source"],
  ["src_haxe/views/todos/FormView.hx", "haxe_source"],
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
if (!railsRoutesController.includes("redirectToLocation(Routes.todosPath()")) {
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
if (!compilerCollision || compilerCollision.status === 0 || !compilerCollision.stderr.includes("RailsHx refuses to overwrite Rails-owned migration db/migrate/20260101000000_create_todos.rb")) {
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
  'self.render(template: "controllers/todos/index", locals: {todos: Todo.all().to_a()})',
  'self.render(template: "controllers/todos/new", locals: {todo: todo}, status: :unprocessable_entity)',
  'self.params().require("todo").permit([:title, :is_completed])',
]);
assertIncludes("ruby/app/views/controllers/todos/index.html.erb", [
  "<% todos.each do |todo| %>",
  '<%= render partial: "controllers/todos/todo", locals: {todo: todo} %>',
]);
assertIncludes("ruby/test/generated/models/todo_haxe_test.rb", [
  "# Generated by RailsHx from @:railsTest.",
  'test "title is required" do',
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
  "test/generated/controllers/todos_controller_haxe_test.rb",
  adapterExampleTest,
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
    requiredFiles: ["test/generated/models/todo_haxe_test.rb", "test/generated/controllers/todos_controller_haxe_test.rb", adapterExampleTest],
    output: `${scaffoldTests.stdout}${scaffoldTests.stderr}`,
  });
}

expectRspecScaffoldRuns(railsProbe.status === 0 || requireRails);
expectUniqueMigrationVersions();
expectGuidesShowTheScaffold();
expectRailsNamesAndTimestamps();
expectSharedHotwireHooksBuild();
expectScaffoldKeepsInstalledApp(railsProbe.status === 0 || requireRails);

function scaffoldInto(appDir, args, options = {}) {
  return run("ruby", ["-I", join(root, "lib"), join(root, "scripts", "rails", "scaffold.rb"), ...args, "--output", appDir], options);
}

function migrationVersion(appDir, className) {
  const source = readFileSync(join(appDir, "src_haxe", "migrations", `${className}.hx`), "utf8");
  const match = /timestamp: "([0-9]{14})"/.exec(source);
  if (!match) {
    console.error(`[scaffold-cli] ${className}.hx has no 14-digit migration timestamp.`);
    process.exit(1);
  }
  return match[1];
}

// haxe_ruby-5ef1.37 part 1: every scaffold migration had the version
// 20260101000000, so the second scaffold of an app made a duplicate version
// and Rails raised on it.
//
// Each scaffold now gets its own version by the rule of Rails'
// `next_migration_number`: the current time, or the highest existing version
// plus one. The existing versions here are in the future, so the expected
// values do not depend on the clock.
function expectUniqueMigrationVersions() {
  const appDir = join(root, "test", ".generated", "scaffold_cli_versions");
  const failVersions = (message, result) => {
    if (result) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
    }
    console.error(`[scaffold-cli] migration versions: ${message}`);
    process.exit(1);
  };
  rmSync(appDir, { force: true, recursive: true });

  // Two scaffolds one after the other, most often in the same second.
  scaffoldInto(appDir, ["--model", "Todo", "--fields", "title:String"]);
  scaffoldInto(appDir, ["--model", "Note", "--fields", "title:String"]);
  const todo = migrationVersion(appDir, "CreateTodos");
  const note = migrationVersion(appDir, "CreateNotes");
  if (todo === "20260101000000" || !(note > todo)) {
    failVersions(`CreateTodos has ${todo} and CreateNotes has ${note}; the second must be a later version`);
  }

  // The same scaffold again keeps its version, with and without --force:
  // Rails may have applied it.
  for (const extraArgs of [[], ["--force"]]) {
    scaffoldInto(appDir, ["--model", "Todo", "--fields", "title:String", ...extraArgs]);
    if (migrationVersion(appDir, "CreateTodos") !== todo) {
      failVersions(`a second run of the Todo scaffold ${extraArgs.join(" ")} changed its migration version`);
    }
  }

  // A Rails-owned migration file and a Haxe source that has no Ruby file yet
  // both count as used versions.
  writeRuntimeFile(appDir, "db/migrate/20990101000000_create_legacy.rb", "class CreateLegacy < ActiveRecord::Migration[7.1]\nend\n");
  scaffoldInto(appDir, ["--model", "Tag", "--fields", "name:String"]);
  if (migrationVersion(appDir, "CreateTags") !== "20990101000001") {
    failVersions(`CreateTags has ${migrationVersion(appDir, "CreateTags")}, expected the version after db/migrate/20990101000000_create_legacy.rb`);
  }
  scaffoldInto(appDir, ["--model", "Label", "--fields", "name:String"]);
  if (migrationVersion(appDir, "CreateLabels") !== "20990101000002") {
    failVersions(`CreateLabels has ${migrationVersion(appDir, "CreateLabels")}, expected the version after the CreateTags source`);
  }

  // An explicit version stays the caller's choice, and fails closed.
  scaffoldInto(appDir, ["--model", "Pin", "--fields", "name:String", "--timestamp", "20270101000000"]);
  if (migrationVersion(appDir, "CreatePins") !== "20270101000000") {
    failVersions("--timestamp did not set the migration version");
  }
  for (const [value, diagnostic] of [
    ["20990101000001", "Migration timestamp 20990101000001 is already used by another migration of this app"],
    ["2027", "--timestamp must be a 14-digit Rails migration timestamp"],
  ]) {
    const rejected = scaffoldInto(appDir, ["--model", "Badge", "--fields", "name:String", "--timestamp", value], { allowFailure: true });
    if (rejected.status === 0 || !rejected.stderr.includes(diagnostic) || existsSync(join(appDir, "src_haxe", "models", "Badge.hx"))) {
      failVersions(`--timestamp ${value} was not rejected before the first scaffold file was written`, rejected);
    }
  }
}

// haxe_ruby-fj0j.51: a scaffold has the names and the timestamps of
// `rails generate scaffold`, and an app of an earlier release keeps its table.
// The names of more words are in test/generators/model_names_test.rb.
function expectRailsNamesAndTimestamps() {
  const appDir = join(root, "test", ".generated", "scaffold_cli_names");
  rmSync(appDir, { force: true, recursive: true });
  const build = () => compileWithFirstAvailableReflaxe(join(appDir, "ruby"), { projectDir: appDir });
  const read = (path) => readFileSync(join(appDir, path), "utf8");
  const migration = (name) => {
    const directory = join(appDir, "ruby", "db", "migrate");
    return readFileSync(join(directory, readdirSync(directory).find((file) => file.endsWith(`_${name}.rb`))), "utf8");
  };

  scaffoldInto(appDir, ["--model", "Category", "--fields", "title:string,prefs:json"]);
  const admin = scaffoldInto(appDir, ["--model", "Admin::Category", "--fields", "title:string", "--controller"]);
  // One file cannot import both classes with the name Category.
  const adminRoute = 'namespace("admin", { resources(models.admin.Category, controllers.admin.CategoriesController); });';
  if (!admin.stdout.includes(adminRoute) || !read("src_haxe/routes/AppRoutes.hx").includes(adminRoute)) failInstalledNames(`the scaffold must add the namespace route:\n${admin.stdout}`);
  build();
  assertIncludesFrom(appDir, "ruby/app/models/category.rb", ['self.table_name = "categories"']);
  assertIncludesFrom(appDir, "ruby/app/models/admin/category.rb", ["class Admin::Category < ApplicationRecord", 'self.table_name = "admin_categories"']);
  assertIncludesFrom(appDir, "ruby/config/routes.rb", ["  resources :categories\n  namespace :admin do\n    resources :categories\n  end"]);
  assertIncludesFrom(appDir, "ruby/app/controllers/categories_controller.rb", [
    // The form has no input for a JSON column.
    'self.params().require("category").permit([:title])',
  ]);
  assertIncludesFrom(appDir, "src_haxe/models/Category.hx", ["@:railsTimestamps", "public var createdAt:rails.active_support.TimeWithZone;"]);
  for (const [name, table] of [["create_categories", "categories"], ["create_admin_categories", "admin_categories"]]) {
    const text = migration(name);
    if (!text.includes(`create_table :${table} `) || text.split("t.timestamps").length !== 2 || text.includes("created_at")) {
      failInstalledNames(`${name} must create ${table} with the timestamps once:\n${text}`);
    }
  }

  // The files of an earlier release: the table `categorys` without timestamps.
  rmSync(appDir, { force: true, recursive: true });
  scaffoldInto(appDir, ["--model", "Category", "--fields", "title:string", "--controller"]);
  const earlier = (text) => text.replace(/\n@:railsTimestamps/, "").replace(/\n\n\t@:railsColumn[^\n]*\n\tpublic var (created|updated)At[^\n]*/g, "")
    .replace(/,\n[^\n]*timestamps: true/, "").replaceAll("categories", "categorys").replaceAll("Categories", "Categorys");
  const files = {};
  const manifestPath = join(appDir, ".railshx", "manifest.json");
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  for (const [from, to] of [
    ["models/Category.hx", "models/Category.hx"],
    ["migrations/CreateCategories.hx", "migrations/CreateCategorys.hx"],
    ["controllers/CategoriesController.hx", "controllers/CategorysController.hx"],
  ]) {
    files[to] = earlier(read(`src_haxe/${from}`));
    rmSync(join(appDir, "src_haxe", from));
    writeFileSync(join(appDir, "src_haxe", to), files[to]);
    const entry = manifest.outputs.find((candidate) => candidate.output === `src_haxe/${from}`);
    entry.output = `src_haxe/${to}`;
    entry.sha256 = createHash("sha256").update(files[to]).digest("hex");
  }
  writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  rmSync(join(appDir, "src_haxe", "views", "categories"), { recursive: true });
  const again = scaffoldInto(appDir, ["--model", "Category", "--fields", "title:string", "--controller"]);
  for (const [path, text] of Object.entries(files)) {
    if (read(`src_haxe/${path}`) !== text) failInstalledNames(`a second run changed ${path} of an earlier release:\n${read(`src_haxe/${path}`)}`);
  }
  if (existsSync(join(appDir, "src_haxe", "migrations", "CreateCategories.hx"))) failInstalledNames("a second run made a second table");
  if (!again.stdout.includes("The table categorys has no timestamps")) failInstalledNames(`the scaffold must say that the timestamps are missing:\n${again.stdout}`);
}

// The guides show code of the scaffold. Each block after `<!-- scaffold: PATH -->`
// is a part of the file that the commands of the guide write.
function expectGuidesShowTheScaffold() {
  const appDir = join(root, "test", ".generated", "scaffold_cli_guides");
  rmSync(appDir, { force: true, recursive: true });
  for (const guide of ["getting-started.md", "railshx-generator-workflows.md"]) {
    const text = readFileSync(join(root, "docs", guide), "utf8");
    const commands = [...text.matchAll(/^bin\/rails generate hxruby:scaffold (City|Trip) (.*)$/gm)];
    const blocks = [...text.matchAll(/^<!-- scaffold: (\S+) -->\n```haxe\n([^]*?)```$/gm)];
    if (commands.length !== 2 || blocks.length === 0) failInstalledNames(`docs/${guide} must have the two scaffold commands and their code`);
    for (const [, model, fields] of commands) scaffoldInto(appDir, ["--model", model, ...fields.replaceAll("'", "").split(" ")]);
    for (const [, path, code] of blocks) {
      if (!readFileSync(join(appDir, path), "utf8").includes(code)) failInstalledNames(`docs/${guide} shows code that ${path} does not have:\n${code}`);
    }
  }
}

function failInstalledNames(message) {
  console.error(`[scaffold-cli] names: ${message}`);
  process.exit(1);
}

// haxe_ruby-5ef1.37 part 2: `hotwire-hooks.hxml` is one file for the whole
// app. The second `--hotwire` scaffold wrote its own exporter over the first
// one's, so `haxe hotwire-hooks.hxml` stopped exporting the first hooks.
function expectSharedHotwireHooksBuild() {
  const appDir = join(root, "test", ".generated", "scaffold_cli_hotwire_shared");
  const hooksPath = join(appDir, "hotwire-hooks.hxml");
  const readHooks = () => readFileSync(hooksPath, "utf8");
  const failHooks = (message, result) => {
    if (result) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
    }
    console.error(`[scaffold-cli] shared hotwire-hooks.hxml: ${message}`);
    process.exit(1);
  };
  const hotwire = (model, extraArgs = []) => scaffoldInto(appDir, ["--model", model, "--fields", "title:String", "--controller", "--hotwire", ...extraArgs]);
  const expectExports = (resources) => {
    rmSync(join(appDir, "test", "e2e"), { force: true, recursive: true });
    run("haxe", ["hotwire-hooks.hxml"], { cwd: appDir });
    for (const resource of resources) {
      if (!existsSync(join(appDir, "test", "e2e", `${resource}_hotwire_hooks.ts`))) {
        failHooks(`haxe hotwire-hooks.hxml did not export test/e2e/${resource}_hotwire_hooks.ts`);
      }
    }
  };
  rmSync(appDir, { force: true, recursive: true });

  hotwire("Todo");
  const first = readHooks();
  hotwire("Note");
  const merged = readHooks();
  if (!merged.startsWith(first) || !merged.includes("\n--next\n") || !merged.includes("--main tools.ExportNoteHotwireHooks")) {
    process.stdout.write(merged);
    failHooks("the second --hotwire scaffold did not add its exporter after the first one");
  }
  expectExports(["todo", "note"]);

  // The same scaffold again adds nothing.
  hotwire("Note");
  if (readHooks() !== merged) {
    failHooks("a second run of the Note scaffold changed the file");
  }

  // The file of an earlier release ran its exporter with `--run`. Haxe gives
  // every later line to that program, so the merge also replaces `--run`.
  const legacy = "-cp src_haxe\n-lib railshx.client\n--run tools.ExportTodoHotwireHooks\n";
  writeFileSync(hooksPath, legacy);
  const manifestPath = join(appDir, ".railshx", "manifest.json");
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  manifest.outputs.find((entry) => entry.output === "hotwire-hooks.hxml").sha256 = createHash("sha256").update(legacy).digest("hex");
  writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  hotwire("Tag");
  const upgraded = readHooks();
  if (upgraded.includes("--run") || !upgraded.includes("--main tools.ExportTodoHotwireHooks\n--interp") || !upgraded.includes("--main tools.ExportTagHotwireHooks")) {
    process.stdout.write(upgraded);
    failHooks("the merge into a `--run` file of an earlier release would not run both exporters");
  }
  expectExports(["todo", "tag"]);

  // A file the user edited stays byte for byte, with and without --force, and
  // the scaffold prints the block to add.
  const edited = `# exported for Playwright\n${upgraded}`;
  writeFileSync(hooksPath, edited);
  for (const extraArgs of [[], ["--force"]]) {
    const kept = hotwire("Label", extraArgs);
    if (readHooks() !== edited) {
      failHooks(`hxruby:scaffold ${extraArgs.join(" ")} changed a hotwire-hooks.hxml that the user edited`);
    }
    for (const notice of [
      "Kept the existing hotwire-hooks.hxml. It does not export the Label hooks yet.",
      "[rails:scaffold]   --next",
      "[rails:scaffold]   --main tools.ExportLabelHotwireHooks",
      "[rails:scaffold]   --interp",
    ]) {
      if (!kept.stdout.includes(notice)) {
        failHooks(`hxruby:scaffold did not print the notice: ${notice}`, kept);
      }
    }
  }
}

// haxe_ruby-5ef1.34: a scaffold in an app that `hxruby:install` prepared.
//
// The scaffold used to write its own build.hxml and Main.hx over the
// installed ones. The new build had no compiler library, output directory or
// compiler macros, so the app did not compile and the scaffold's test never
// reached `bin/rails test`.
//
// This check plays the user: install into a Rails app, scaffold, compile with
// the installed build.hxml, and let Rails run the scaffold's Haxe-authored tests
// of the model and of the seven actions.
function expectScaffoldKeepsInstalledApp(railsAvailable) {
  const appDir = join(root, "test", ".generated", "scaffold_cli_installed");
  const shared = ["build.hxml", "src_haxe/routes/Routes.hx", "config/routes.rb"];
  // A line of the user stays, and the scaffold adds its route below its marker.
  const withRoute = 'Rails.application.routes.draw do\n  # RailsHx pages (added by hxruby:scaffold).\n  resources :notes\n  get "/mine", to: "home#index"\nend\n';
  const read = (file) => readFileSync(join(appDir, file), "utf8");
  const failInstalled = (message) => {
    console.error(`[scaffold-cli] installed app: ${message}`);
    process.exit(1);
  };
  const scaffold = (extraArgs = []) => run("ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "scaffold.rb"),
    "--model",
    "Note",
    "--fields",
    "title:String",
    "--controller",
    "--output",
    appDir,
    ...extraArgs,
  ]);

  rmSync(appDir, { force: true, recursive: true });
  writeRailsHostFiles(appDir);
  // Rails-owned routes and layout, as in an app from `rails new`. The install
  // keeps both, so the scaffold must not claim config/routes.rb either.
  writeRuntimeFile(appDir, "config/routes.rb", withRoute.replace(/  # RailsHx.*\n.*\n/, ""));
  writeRuntimeFile(appDir, "app/views/layouts/application.html.erb", "<!DOCTYPE html>\n<html>\n  <body>\n    <%= yield %>\n  </body>\n</html>\n");
  run("ruby", ["-I", join(root, "lib"), join(root, "scripts", "rails", "app.rb"), "--output", appDir, "--name", "InstalledApp"]);
  const installed = Object.fromEntries(shared.map((file) => [file, read(file)]));
  for (const expected of ["-lib reflaxe.ruby", "-D ruby_output=.", "--macro reflaxe.ruby.CompilerInit.Start()", '--macro reflaxe.ruby.AppSources.include("src_haxe", ["client", "tools"])', '--macro include("test_haxe")']) {
    if (!installed["build.hxml"].includes(expected)) {
      failInstalled(`the install did not write the build line ${expected}`);
    }
  }

  // The first run adds the route and its helpers. Each later run, with and
  // without --force, keeps every shared file byte for byte.
  let notices = "";
  let notesVersion = null;
  for (const extraArgs of [[], ["--force"]]) {
    notices = scaffold(extraArgs).stdout;
    notesVersion ??= migrationVersion(appDir, "CreateNotes");
    if (migrationVersion(appDir, "CreateNotes") !== notesVersion) {
      failInstalled(`hxruby:scaffold ${extraArgs.join(" ")} changed the version of the existing CreateNotes migration`);
    }
    if (read("build.hxml") !== installed["build.hxml"]) failInstalled("hxruby:scaffold changed build.hxml");
    if (read("config/routes.rb") !== withRoute) failInstalled(`config/routes.rb must have the route once:\n${read("config/routes.rb")}`);
    for (const helper of ["notesPath():String", "newNotePath():String", "editNotePath(id:RouteParam):String", "notePath(id:RouteParam):String"]) {
      if (read("src_haxe/routes/Routes.hx").split(`function ${helper}`).length !== 2) failInstalled(`Routes.hx must have ${helper} once`);
    }
    if (existsSync(join(appDir, "src_haxe", "routes", "AppRoutes.hx"))) {
      failInstalled("hxruby:scaffold wrote a Haxe route source for the Rails-owned config/routes.rb");
    }
  }
  for (const file of [
    "src_haxe/models/Note.hx",
    "src_haxe/migrations/CreateNotes.hx",
    "src_haxe/controllers/NotesController.hx",
    "src_haxe/views/notes/IndexView.hx",
    "test_haxe/models/NoteHaxeTest.hx",
  ]) {
    if (!existsSync(join(appDir, file))) {
      failInstalled(`hxruby:scaffold did not write ${file}`);
    }
  }
  for (const notice of [
    "Kept the existing build.hxml. The build already compiles the new classes.",
  ]) {
    if (!notices.includes(notice)) {
      process.stdout.write(notices);
      failInstalled(`hxruby:scaffold did not print the notice: ${notice}`);
    }
  }

  // An app from an older version has a main class and no AppSources line. The
  // scaffold prints exactly the imports that the main class needs.
  const readImports = (text) => text.split(/\r?\n/).map((line) => /^\[rails:scaffold\]   (import [A-Za-z0-9_.]+;)$/.exec(line)).filter(Boolean).map((match) => match[1]);
  const olderBuild = installed["build.hxml"].replace(/^--macro reflaxe\.ruby\.AppSources.*$/m, "-main Main");
  writeFileSync(join(appDir, "build.hxml"), olderBuild);
  writeFileSync(join(appDir, "src_haxe", "Main.hx"), "class Main {\n\tstatic function main() {}\n}\n");
  const olderNotices = scaffold().stdout;
  const imports = readImports(olderNotices);
  const expectedImports = ["import controllers.NotesController;", "import migrations.CreateNotes;", "import models.Note;"];
  // The build includes test_haxe, so the test needs no import.
  if (JSON.stringify(imports) !== JSON.stringify(expectedImports) || !olderNotices.includes("Add these lines to src_haxe/Main.hx:")) {
    process.stdout.write(olderNotices);
    failInstalled(`hxruby:scaffold printed the imports ${JSON.stringify(imports)}, expected ${JSON.stringify(expectedImports)}`);
  }
  writeFileSync(join(appDir, "src_haxe", "Main.hx"), `${imports.join("\n")}\n${read("src_haxe/Main.hx")}`);
  if (readImports(scaffold().stdout).length > 0) {
    failInstalled("hxruby:scaffold still asks for imports that src_haxe/Main.hx has");
  }
  rmSync(join(appDir, "src_haxe", "Main.hx"));
  writeFileSync(join(appDir, "build.hxml"), installed["build.hxml"]);

  // A second scaffold in the same app (haxe_ruby-5ef1.37). Its migration
  // needs its own version: Rails raises on a duplicate one in `db:migrate`.
  const tagNotices = scaffoldInto(appDir, ["--model", "Tag", "--fields", "name:String"]).stdout;
  if (readImports(tagNotices).length > 0) {
    process.stdout.write(tagNotices);
    failInstalled("the second scaffold asks for imports, but the build compiles each class");
  }
  const tagsVersion = migrationVersion(appDir, "CreateTags");
  if (!(tagsVersion > notesVersion)) {
    failInstalled(`the second scaffold has the migration version ${tagsVersion}, not later than ${notesVersion} of the first`);
  }

  // Every kind of input, a reference with and without `!`, a namespace and an
  // irregular plural. Rails runs the generated request tests of both below.
  const trip = scaffoldInto(appDir, ["--model", "Trip", "title:string!", "body:text", "count:integer!", "order:integer", "price:decimal", "open:boolean", "starts_on:date", "leaves_at:datetime", "opens_at:time", "tag:references", "status:enum{draft,in_review}", "settings:json"]).stdout;
  if (!trip.includes("The pages leave out settings.")) failInstalled(`the scaffold must name the field without an input:\n${trip}`);
  scaffoldInto(appDir, ["--model", "Admin::Person", "name:string!", "trip:references!", "kind:enum{boss,worker}!", "born_on:date!"]);
  assertIncludesFrom(appDir, "src_haxe/views/trips/FormView.hx", [
    "<number_field name=${Trip.f.count} />",
    '<number_field name=${Trip.f.price} step="any" />',
    "<date_field name=${Trip.f.starts_on} />",
    "<datetime_field name=${Trip.f.leaves_at} />",
    "<select name=${Trip.f.tagId} options=${tags} value=${Tag.f.id} label=${Tag.f.name} include_blank />",
    "<select name=${Trip.f.status} options=${TripStatus} include_blank />",
  ]);

  // Compile with the installed build.hxml. Only the library line is replaced,
  // by the class paths of this checkout.
  writeFileSync(join(appDir, "build.local.hxml"), `${installed["build.hxml"].split(/\r?\n/).filter((line) => line !== "-lib reflaxe.ruby").join("\n")}\n`);
  const compile = run("haxe", [
    "build.local.hxml",
    "-cp",
    join(root, "std"),
    "-cp",
    join(root, "std", "ruby", "_std"),
    "-cp",
    join(root, "src"),
    "-cp",
    join(root, "vendor", "reflaxe", "src"),
  ], { cwd: appDir, allowFailure: true });
  if (compile.status !== 0) {
    reportHaxeFailure(compile);
    failInstalled("the installed app did not compile after hxruby:scaffold");
  }
  const noteTest = "test/generated/models/note_haxe_test.rb";
  const tagTest = "test/generated/models/tag_haxe_test.rb";
  const requestTests = ["notes", "tags", "trips", "admin/people"].map((name) => `test/generated/controllers/${name}_controller_haxe_test.rb`);
  for (const file of [
    "app/controllers/home_controller.rb",
    "app/controllers/notes_controller.rb",
    "app/models/note.rb",
    "app/views/controllers/notes/index.html.erb",
    `db/migrate/${notesVersion}_create_notes.rb`,
    `db/migrate/${tagsVersion}_create_tags.rb`,
    noteTest,
    tagTest,
    ...requestTests,
  ]) {
    if (!existsSync(join(appDir, file))) {
      failInstalled(`the compile did not emit ${file}`);
    }
    if (file.endsWith(".rb")) {
      run("ruby", ["-c", join(appDir, file)]);
    }
  }
  if (read("config/routes.rb").includes("Generated by RailsHx")) {
    failInstalled("the compile replaced the Rails-owned config/routes.rb");
  }

  if (!railsAvailable) {
    process.stdout.write("[scaffold-cli] Skipped the Rails test run of the installed app; Rails gems are unavailable.\n");
    return;
  }
  const env = { ...process.env, RAILS_ENV: "test" };
  run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"], { cwd: appDir, env });
  // Rails applied both versions, each from its own migration.
  const applied = run("bundle", ["exec", "ruby", "bin/rails", "runner", "puts ActiveRecord::Base.connection_pool.schema_migration.versions.sort.join(',')"], { cwd: appDir, env });
  if (!applied.stdout.includes(`${notesVersion},${tagsVersion}`)) {
    process.stdout.write(applied.stdout);
    failInstalled(`db:migrate did not apply the versions ${notesVersion} and ${tagsVersion}`);
  }
  const tests = run("bundle", ["exec", "ruby", "bin/rails", "test", "-v"], { cwd: appDir, allowFailure: true, env });
  requireRailsRanTests({
    label: "scaffold-cli installed app",
    appDir,
    requiredFiles: [noteTest, tagTest, ...requestTests],
    output: `${tests.stdout}${tests.stderr}`,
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
  writeRuntimeFile(runtimeDir, adapterExampleTest, readFileSync(join(adapterExampleOutput, adapterExampleTest), "utf8"));

  writeRailsHostFiles(runtimeDir);

  writeRuntimeFile(runtimeDir, "test/controllers/todos_controller_test.rb", `require "test_helper"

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

// The RSpec scaffold, and the specs of examples/rails_test_adapters, in an app
// that uses RSpec: the host app plus rspec-rails, with the files that
// `rails generate rspec:install` writes (.rspec, spec/spec_helper.rb,
// spec/rails_helper.rb). The generated specs `require "rails_helper"`, so they
// run only in such an app. rails-test-evidence.js reads the output of
// `rspec --format documentation` and requires a passing line for every
// example, so the lane cannot pass with no spec run.
function expectRspecScaffoldRuns(railsAvailable) {
  const appDir = join(root, "test", ".generated", "scaffold_cli_rspec_runtime");
  const scaffoldSpecs = ["spec/generated/models/comment_haxe_spec.rb", "spec/generated/controllers/comments_controller_haxe_spec.rb"];
  rmSync(appDir, { force: true, recursive: true });
  copyTree(join(rspecScaffoldDir, "ruby", "app"), join(appDir, "app"));
  copyTree(join(rspecScaffoldDir, "ruby", "db", "migrate"), join(appDir, "db", "migrate"));
  copyTree(join(rspecScaffoldDir, "ruby", "spec"), join(appDir, "spec"));
  for (const spec of adapterExampleSpecs) {
    writeRuntimeFile(appDir, spec, readFileSync(join(adapterExampleOutput, spec), "utf8"));
  }
  writeRailsHostFiles(appDir, { rspec: true });
  // Rails-owned host routes for the example request spec: it expects a page
  // with the heading "ok" at "/" and a redirect from "/legacy" to "/". The pages
  // of the RSpec scaffold need the route that the scaffold wrote in Haxe.
  writeRuntimeFile(appDir, "config/routes.rb", `Rails.application.routes.draw do
  root to: ->(_env) { [200, {"content-type" => "text/html"}, ["<h1>ok</h1>"]] }
  get "/legacy", to: redirect("/")
  resources :comments
end
`);
  for (const file of [...scaffoldSpecs, ...adapterExampleSpecs, "config/routes.rb"]) {
    run("ruby", ["-c", join(appDir, file)]);
  }

  if (!railsAvailable) {
    process.stdout.write("[scaffold-cli] Skipped the RSpec run of the generated specs; Rails gems are unavailable.\n");
    return;
  }
  const env = { ...process.env, RAILS_ENV: "test" };
  const rspecProbe = run("bundle", ["exec", "rspec", "--version"], { cwd: appDir, allowFailure: true });
  if (rspecProbe.status !== 0) {
    if (!requireRails) {
      process.stdout.write("[scaffold-cli] Skipped the RSpec run of the generated specs; the rspec-rails gem is unavailable.\n");
      process.stdout.write("[scaffold-cli] Set REQUIRE_RAILS=1 to make this lane mandatory.\n");
      return;
    }
    process.stdout.write("[scaffold-cli] rspec-rails missing; running bundle install because REQUIRE_RAILS=1.\n");
    run("bundle", ["install"], { cwd: appDir });
  }
  run("bundle", ["exec", "ruby", "bin/rails", "generate", "rspec:install"], { cwd: appDir, env });
  for (const file of [".rspec", "spec/spec_helper.rb", "spec/rails_helper.rb"]) {
    if (!existsSync(join(appDir, file))) {
      console.error(`[scaffold-cli] rails generate rspec:install did not write ${file}.`);
      process.exit(1);
    }
  }
  run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"], { cwd: appDir, env });
  const specs = run("bundle", ["exec", "rspec", "--format", "documentation"], { cwd: appDir, allowFailure: true, env });
  requireRailsRanTests({
    label: "scaffold-cli rspec",
    framework: "rspec",
    appDir,
    requiredFiles: [...scaffoldSpecs, ...adapterExampleSpecs],
    output: `${specs.stdout}${specs.stderr}`,
  });
}

// The files of a small Rails app with a database: what `rails new` gives an
// app before RailsHx adds anything. With `rspec`, the app uses RSpec instead
// of Minitest: the Gemfile has rspec-rails in the group that the rspec-rails
// install instructions name, and the app has no test/test_helper.rb.
function writeRailsHostFiles(baseDir, { rspec = false } = {}) {
  writeRuntimeFile(baseDir, "Gemfile", `source "https://rubygems.org"

gem "rails", ">= 7.0"
gem "sqlite3", "~> 2.10", ">= 2.10.2"
${rspec ? `
group :development, :test do
  gem "rspec-rails", ">= 8.0"
end
` : ""}`);

  writeRuntimeFile(baseDir, "config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);

  writeRuntimeFile(baseDir, "Rakefile", `require_relative "config/application"

Rails.application.load_tasks
`);

  writeRuntimeFile(baseDir, "config/application.rb", `require "rails"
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

  writeRuntimeFile(baseDir, "config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  writeRuntimeFile(baseDir, "bin/rails", `#!/usr/bin/env ruby
APP_PATH = File.expand_path("../config/application", __dir__)
require_relative "../config/boot"
require "rails/commands"
`);

  writeRuntimeFile(baseDir, "config/database.yml", `test:
  adapter: sqlite3
  database: db/test.sqlite3
`);

  writeRuntimeFile(baseDir, "app/models/application_record.rb", `class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end
`);

  writeRuntimeFile(baseDir, "app/controllers/application_controller.rb", `class ApplicationController < ActionController::Base
end
`);

  if (rspec) {
    return;
  }
  writeRuntimeFile(baseDir, "test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

ActiveRecord::Migration.maintain_test_schema!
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

function writeRuntimeFile(baseDir, relativePath, content) {
  const fullPath = join(baseDir, relativePath);
  mkdirSync(dirname(fullPath), { recursive: true });
  writeFileSync(fullPath, content);
}

// Compiles a scaffold project (`src_haxe`, plus the project root when it has
// `test_haxe`), or the directories in `options.classPaths`.
function compileWithFirstAvailableReflaxe(rubyOutput, options = {}) {
  const projectDir = options.projectDir ?? outputDir;
  const classPaths = options.classPaths
    ?? [join(projectDir, "src_haxe"), ...(existsSync(join(projectDir, "test_haxe")) ? [projectDir] : [])];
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
      ...classPaths.flatMap((classPath) => ["-cp", classPath]),
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      ...(classPaths.some((classPath) => existsSync(join(classPath, "Main.hx")))
        ? ["-main", "Main"]
        : ["--macro", `reflaxe.ruby.AppSources.include(${JSON.stringify(classPaths[0])}, ["client", "tools"])`, "--macro", 'include("test_haxe")']),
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

#!/usr/bin/env node

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "model_generator");
const collisionDir = join(root, "test", ".generated", "model_generator_collision");

rmSync(outputDir, { force: true, recursive: true });
rmSync(collisionDir, { force: true, recursive: true });

run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "model.rb"),
  "Todo",
  "title:string!",
  "completed:boolean:index",
  "price:decimal{10,2}",
  "user:references!",
  "--validate",
  "title,presence",
  "--timestamp",
  "20260101020101",
  "--migration-version",
  "8.1",
  "--output",
  outputDir,
]);

mkdirSync(join(outputDir, "src_haxe", "models"), { recursive: true });
writeFileSync(join(outputDir, "src_haxe", "models", "User.hx"), [
  "package models;",
  "",
  "@:railsModel(\"users\")",
  "class User extends rails.active_record.Base<User> {",
  "\t@:railsColumn({primaryKey: true, dbType: \"bigint\"})",
  "\tpublic var id:Int;",
  "}",
  "",
].join("\n"));
writeFileSync(join(outputDir, "src_haxe", "Main.hx"), [
  "import migrations.CreateTodos;",
  "import models.Todo;",
  "import models.User;",
  "",
  "class Main {",
  "\tstatic function main() {",
  "\t\tvar todo:Todo = null;",
  "\t\tvar user:User = null;",
  "\t\tvar migration:Class<CreateTodos> = null;",
  "\t\tSys.println(todo == null && user == null && migration != null);",
  "\t}",
  "}",
  "",
].join("\n"));

assertIncludes("src_haxe/models/Todo.hx", [
  "class Todo extends rails.active_record.Base<Todo>",
  "@:railsModel(\"todos\")",
  "@:railsTimestamps",
  "@:railsColumn({nullable: false})",
  "public var title:String;",
  "@:railsColumn({index: true})",
  "public var completed:Null<Bool>;",
  "@:railsColumn({dbType: \"decimal\", precision: 10, scale: 2})",
  "public var price:Null<Float>;",
  "@:railsColumn({nullable: false})",
  "public var userId:Int;",
  "@:belongsTo({foreignKey: \"userId\", optional: false})",
  "public var user:rails.ActiveRecord.BelongsTo<User>;",
  "@:validates({presence: true})",
  "public var titleValidation:rails.ActiveRecord.Validation<String>;",
]);
assertIncludes("src_haxe/migrations/CreateTodos.hx", [
  "class CreateTodos extends Migration",
  'timestamp: "20260101020101"',
  'version: "8.1"',
  'CreateTable("todos", {',
  'Column("title", StringColumn({nullable: false})),',
  'Column("completed", BooleanColumn({})),',
  'Index(["completed"], {}),',
  'Column("price", DecimalColumn({precision: 10, scale: 2})),',
  'Reference("user", {nullable: false, foreignKey: true}),',
]);

const manifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
for (const [output, kind, source] of [
  ["src_haxe/models/Todo.hx", "haxe_model_source", "hxruby:model"],
  ["src_haxe/migrations/CreateTodos.hx", "haxe_migration_source", "hxruby:migration"],
]) {
  const entry = manifest.outputs.find((candidate) => candidate.output === output);
  if (!entry || entry.kind !== kind || entry.source !== source || !entry.sha256) {
    console.error(`Model generator manifest missing expected ${output} ${kind} entry.`);
    process.exit(1);
  }
}

if (!compileWithFirstAvailableReflaxe(join(outputDir, "ruby"))) {
  console.error("Unable to compile generated model Haxe through Reflaxe.");
  process.exit(1);
}

assertIncludes("ruby/app/models/todo.rb", [
  "class Todo < ApplicationRecord",
  // The generated `foreignKey: "userId"` is the key Rails derives, so the compiler does not print it.
  "belongs_to :user, optional: false",
  "validates :title, presence: true",
]);
assertExcludes("ruby/app/models/todo.rb", [
  "__hx_rails_schema",
  "typed_column_count",
  "rails_type: :decimal",
]);
assertIncludes("ruby/db/migrate/20260101020101_create_todos.rb", [
  "class CreateTodos < ActiveRecord::Migration[8.1]",
  "create_table :todos do |t|",
  "t.string :title, null: false",
  "t.boolean :completed",
  "t.index [:completed]",
  "t.decimal :price, precision: 10, scale: 2",
  "t.references :user, null: false, foreign_key: true",
]);

// Every accepted type in one model. It compiles with precise types, and the
// migration has the same columns.
const typesDir = join(root, "test", ".generated", "model_generator_types");
rmSync(typesDir, { force: true, recursive: true });
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "model.rb"),
  "Event",
  ...["name", "code:string{8}!:uniq", "body:text", "count:integer", "total:bigint", "ratio:float", "price:decimal{10,2}"],
  ...["open:boolean", "heldOn:date", "startsAt:datetime!", "opensAt:time", "settings:json", "place:String", "subject:references{polymorphic}:index"],
  "--timestamp",
  "20260101020102",
  "--output",
  typesDir,
]);
writeFileSync(join(typesDir, "src_haxe", "Main.hx"), "import migrations.CreateEvents;\nimport models.Event;\n\nclass Main {\n\tstatic function main() {}\n}\n");
if (!compileWithFirstAvailableReflaxe(join(typesDir, "ruby"), { project: typesDir, defines: ["reflaxe_ruby_strict_types"] })) {
  console.error("Unable to compile a generated model with every field type.");
  process.exit(1);
}
const eventModel = readFileSync(join(typesDir, "src_haxe", "models", "Event.hx"), "utf8");
for (const expected of [
  "public var heldOn:Null<ruby.Date>;",
  "public var startsAt:rails.active_support.TimeWithZone;",
  "public var settings:Null<EventSettings>;",
  "typedef EventSettings = {}",
  '@:belongsTo({polymorphic: true, foreignKey: "subjectId", optional: true})',
  "public var subject:rails.ActiveRecord.BelongsTo<Subject>;",
]) {
  if (!eventModel.includes(expected)) {
    console.error(`models/Event.hx missing expected line: ${expected}\n${eventModel}`);
    process.exit(1);
  }
}
const eventMigration = readFileSync(join(typesDir, "ruby", "db", "migrate", "20260101020102_create_events.rb"), "utf8");
for (const expected of [
  "t.string :code, null: false, limit: 8",
  "t.index [:code], unique: true",
  "t.integer :total, limit: 8",
  "t.date :held_on",
  "t.datetime :starts_at, null: false",
  "t.json :settings",
  "t.string :place, null: false",
  "t.references :subject, polymorphic: true",
]) {
  if (!eventMigration.includes(expected)) {
    console.error(`The migration of Event missing expected line: ${expected}\n${eventMigration}`);
    process.exit(1);
  }
}
if (!readFileSync(join(typesDir, "ruby", "app", "models", "event.rb"), "utf8").includes("belongs_to :subject, polymorphic: true, optional: true")) {
  console.error("The generated Event model lost its polymorphic association.");
  process.exit(1);
}

const pretend = run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "model.rb"),
  "Project",
  "name:string!",
  "--skip-migration",
  "--output",
  outputDir,
  "--pretend",
]);
if (!pretend.stdout.includes("class Project extends rails.active_record.Base<Project>") || existsSync(join(outputDir, "src_haxe", "models", "Project.hx"))) {
  console.error("Model generator --pretend/--skip-migration did not print without writing.");
  process.exit(1);
}

mkdirSync(join(collisionDir, "src_haxe", "models"), { recursive: true });
writeFileSync(join(collisionDir, "src_haxe", "models", "Todo.hx"), "// hand-written model\n");
const collision = run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "model.rb"),
  "Todo",
  "title:string",
  "--output",
  collisionDir,
], { allowFailure: true });
if (collision.status === 0 || !collision.stderr.includes("Refusing to overwrite non-RailsHx-owned file")) {
  process.stdout.write(collision.stdout);
  process.stderr.write(collision.stderr);
  console.error("Model generator did not protect a non-owned model file.");
  process.exit(1);
}

function assertIncludes(relativeFile, expectedLines) {
  const content = readFileSync(join(outputDir, relativeFile), "utf8");
  for (const expected of expectedLines) {
    if (!content.includes(expected)) {
      console.error(`${relativeFile} missing expected line: ${expected}`);
      process.exit(1);
    }
  }
}

function assertExcludes(relativeFile, unexpectedLines) {
  const content = readFileSync(join(outputDir, relativeFile), "utf8");
  for (const unexpected of unexpectedLines) {
    if (content.includes(unexpected)) {
      console.error(`${relativeFile} should not include: ${unexpected}`);
      process.exit(1);
    }
  }
}

function compileWithFirstAvailableReflaxe(rubyOutput, { project = outputDir, defines = [] } = {}) {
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
      ...defines.flatMap((define) => ["-D", define]),
      "-cp",
      join(root, "src"),
      "-cp",
      join(project, "src_haxe"),
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      "Main",
    ], { allowFailure: true });
    if (result.status === 0) {
      return result;
    }
    reportHaxeFailure(result);
  }
  return null;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: root,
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

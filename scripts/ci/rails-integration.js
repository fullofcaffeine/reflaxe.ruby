#!/usr/bin/env node

const {
  existsSync,
  readFileSync,
} = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { requireRailsRanTests } = require("./lib/rails-test-evidence");
const { captureTrackedSchema, requireTrackedSchemaUnchanged } = require("./lib/tracked-schema-guard");

const root = resolve(__dirname, "..", "..");
const appDir = join(root, "examples", "todoapp_rails", "build", "rails");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
let currentStage = "startup";
// Haxe-authored tests (`src/test_haxe/**`). They must be in the materialized
// app, and the request-tests stage requires that Rails ran every test in them.
const haxeAuthoredTestFiles = [
  "test/generated/models/todo_haxe_test.rb",
  "test/generated/models/user_haxe_test.rb",
  "test/generated/controllers/todos_haxe_request_test.rb",
];

// Every `db:migrate` of this lane dumps db/schema.rb, which is tracked. The last one migrates up
// from version zero, so the final dump must equal the file that the lane started with
// (see lib/tracked-schema-guard.js).
const trackedSchema = captureTrackedSchema(appDir);

// This lane proves that Rails consumes the generated todoapp. `todoapp.js compile` is its only input:
// it compiles the Haxe server and client sources and materializes build/rails from scratch.
// The todoapp compile contract and its negative-compile battery are a separate gate
// (`npm run test:todoapp-rails`, mandatory in `npm test`) and must not be repeated here.
stage("materialization", () => run(process.execPath, [join(root, "scripts", "rails", "todoapp.js"), "compile"]));
stage("ruby syntax", () => syntaxCheck([
  "app/models/application_record.rb",
  "app/models/todo.rb",
  "app/models/user.rb",
  "app/models/chat_message.rb",
  "app/controllers/application_controller.rb",
  "app/controllers/todos_controller.rb",
  "app/controllers/users_controller.rb",
  "app/controllers/sessions_controller.rb",
  "app/controllers/chat_messages_controller.rb",
  "config/application.rb",
  "config/environment.rb",
  "config/routes.rb",
  "db/migrate/20260101000000_create_todos.rb",
  "db/migrate/20260101000001_update_todos.rb",
  "db/migrate/20260101000002_update_users.rb",
  "db/migrate/20260101000003_create_chat_messages.rb",
  "db/migrate/20260101000004_add_devise_to_users.rb",
  "db/migrate/20260101000005_deduplicate_todos_user_foreign_key.rb",
  "test/models/todo_test.rb",
  "test/models/user_test.rb",
  "test/models/chat_message_test.rb",
  "test/controllers/todos_controller_test.rb",
  ...haxeAuthoredTestFiles,
]));
stage("template materialization", () => viewContentCheck("app/views/todos/index.html.erb", [
  "RailsHx sample",
  "Typed Rails, polished Ruby.",
  'render partial: "todos/composer"',
  'render partial: "todos/dashboard"',
  "typed_column_count",
]));
stage("template materialization", () => viewContentCheck("app/views/todos/_composer.html.erb", [
  "current_user.name",
  'render partial: "todos/typed_form"',
  "current_user_name",
]));

const railsProbe = stage("bundle probe", () => run("bundle", ["exec", "ruby", "-e", "require 'rails'; puts Rails.version"], {
  cwd: appDir,
  allowFailure: true,
}));

if (railsProbe.status !== 0) {
  const message = "Rails gems are not available for the generated integration app; skipped runtime Rails test pass.";
  if (requireRails) {
    process.stdout.write("[rails-integration] Rails gems missing; running bundle install because REQUIRE_RAILS=1.\n");
    stage("bundle install", () => run("bundle", ["install"], { cwd: appDir }));
  } else {
    process.stdout.write(`[rails-integration] ${message}\n`);
    process.stdout.write("[rails-integration] Set REQUIRE_RAILS=1 after installing app gems to make this lane mandatory.\n");
    process.exit(0);
  }
}

// The exact-removal runtime contract loads migrations that the todoapp smoke compiles into
// tmp/smoke/migration_exact_removal_out. Build only those fixtures here (three compiles), so this
// lane does not depend on test:todoapp-rails having run earlier in the same job.
stage("migration rollback fixtures", () => run(process.execPath, [join(root, "scripts", "ci", "todoapp-rails-smoke.js"), "--migration-rollback-safety-only"]));
stage("exact migration rollback contract", () => run("bundle", ["exec", "ruby", join(root, "scripts", "ci", "migration-exact-removal-runtime.rb")], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test" },
}));

// The migrations must work on a populated database, not only on an empty one. Start from version
// zero, apply only the first migration, insert rows through plain SQL (the models already expect
// later columns), then apply the rest. Two users prove that UpdateUsers can add its unique email
// index to a table with several rows; the todo proves that UpdateTodos and every `down` step run
// against existing data. The rollback first stops at the first migration and requires the seeded
// rows to be intact, then continues to zero, which drops them, so the request tests below still
// start from an empty schema.
// This gate found a real data loss: with an ON DELETE CASCADE foreign key from todos to users, the
// SQLite table rebuild behind `change_column_null :users, ...` deleted every todo. The compiler now
// reports that shape as warning RHX2014 (scripts/ci/todoapp-rails-smoke.js owns its negative test).
stage("migration reset", () => run("bundle", ["exec", "rails", "db:migrate"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test", VERSION: "0" },
}));
stage("first migration", () => run("bundle", ["exec", "rails", "db:migrate"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test", VERSION: "20260101000000" },
}));
stage("seed rows before later migrations", () => railsRunner([
  "connection = ActiveRecord::Base.connection",
  "now = connection.quote(Time.now.utc.strftime('%Y-%m-%d %H:%M:%S'))",
  "%w[Ada Grace].each { |name| connection.execute(%(INSERT INTO users (name, created_at, updated_at) VALUES (#{connection.quote(name)}, #{now}, #{now}))) }",
  "owner_id = connection.select_value('SELECT MIN(id) FROM users')",
  "connection.execute(%(INSERT INTO todos (title, notes, is_completed, user_id, created_at, updated_at) VALUES ('seeded before later migrations', '', 0, #{owner_id}, #{now}, #{now})))",
]));
stage("migration", () => run("bundle", ["exec", "rails", "db:migrate"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test" },
}));
stage("seeded rows after migration", () => railsRunner([
  "connection = ActiveRecord::Base.connection",
  "emails = connection.select_values('SELECT email FROM users ORDER BY id')",
  "raise %(expected two distinct backfilled emails, got #{emails.inspect}) unless emails.length == 2 && emails.uniq.length == 2 && emails.none?(&:nil?)",
  "roles = connection.select_values('SELECT role FROM users')",
  "raise %(expected the default role on existing users, got #{roles.inspect}) unless roles == %w[member member]",
  "priorities = connection.select_values('SELECT priority FROM todos')",
  "raise %(expected the default priority on the existing todo, got #{priorities.inspect}) unless priorities == [0]",
]));
stage("migration rollback to the first migration", () => run("bundle", ["exec", "rails", "db:migrate"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test", VERSION: "20260101000000" },
}));
stage("seeded rows after rollback", () => railsRunner([
  "connection = ActiveRecord::Base.connection",
  "names = connection.select_values('SELECT name FROM users ORDER BY id')",
  "raise %(expected both seeded users after rollback, got #{names.inspect}) unless names == %w[Ada Grace]",
  "titles = connection.select_values('SELECT title FROM todos')",
  "raise %(expected the seeded todo after rollback, got #{titles.inspect}) unless titles == ['seeded before later migrations']",
  "columns = connection.columns('users').map(&:name) + connection.columns('todos').map(&:name)",
  "raise %(rollback left later columns behind: #{columns.inspect}) if (columns & %w[email role encrypted_password priority]).any?",
]));
stage("migration rollback", () => run("bundle", ["exec", "rails", "db:migrate"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test", VERSION: "0" },
}));
stage("migration after rollback", () => run("bundle", ["exec", "rails", "db:migrate"], {
  cwd: appDir,
  env: { ...process.env, RAILS_ENV: "test" },
}));
// `-v` prints one line for each test. The lane requires a passing line for
// every test of the app, the Haxe-authored ones included (see
// lib/rails-test-evidence.js).
const requestTests = stage("request tests", () => run("bundle", ["exec", "rails", "test", "-v"], {
  cwd: appDir,
  allowFailure: true,
  env: { ...process.env, RAILS_ENV: "test" },
}));
requireRailsRanTests({
  label: "rails-integration",
  appDir,
  requiredFiles: haxeAuthoredTestFiles,
  output: `${requestTests.stdout}${requestTests.stderr}`,
});

stage("tracked schema", () => requireTrackedSchemaUnchanged("rails-integration", trackedSchema));

// The todoapp has no namespaced artifacts. A second, small app does: its
// controllers, model and job live in Rails namespaces (`Admin::`, `Billing::`).
// It reuses this app's bundle (see rails-namespaces.js).
stage("namespaced Rails app", () => {
  const result = run(process.execPath, [join(root, "scripts", "ci", "rails-namespaces.js")]);
  process.stdout.write(result.stdout);
});

// Runs Ruby inside the generated app. The script uses the database connection directly because the
// schema is only partly migrated at this point.
function railsRunner(lines) {
  return run("bundle", ["exec", "rails", "runner", lines.join("\n")], {
    cwd: appDir,
    env: { ...process.env, RAILS_ENV: "test" },
  });
}

function syntaxCheck(relativeFiles) {
  for (const relativeFile of relativeFiles) {
    run("ruby", ["-c", join(appDir, relativeFile)]);
  }
}

function viewContentCheck(relativeFile, expectedLines) {
  const path = join(appDir, relativeFile);
  if (!existsSync(path)) {
    console.error(`Expected Rails view file missing: ${path}`);
    process.exit(1);
  }
  const content = readFileSync(path, "utf8");
  for (const expected of expectedLines) {
    if (!content.includes(expected)) {
      console.error(`Rails view file missing expected content: ${expected}`);
      process.exit(1);
    }
  }
}

function stage(name, callback) {
  currentStage = name;
  process.stdout.write(`[rails-integration] stage: ${name}\n`);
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
    process.stderr.write(`[rails-integration] failed during ${currentStage}: ${command} ${args.join(" ")}\n`);
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

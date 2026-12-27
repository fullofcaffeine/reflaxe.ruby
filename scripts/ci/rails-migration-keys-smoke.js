#!/usr/bin/env node

// Foreign keys, backfills, and old migrations of `@:railsMigration`
// (haxe_ruby-w7fn.5, haxe_ruby-5ef1.25).
//
// The snapshot case `rails_migration_keys` owns the generated text. This smoke
// owns what a snapshot cannot show:
//   1. Each mistake in test/fixtures/rails_migration_keys/cases.json is
//      reported at the given place. A warning is RHX2047, and an error under
//      -D reflaxe_ruby_strict_migration_keys. The valid fixture compiles
//      without a report although `Note` has no `title` today.
//   2. An app that repaired a foreign key in a later migration still runs its
//      migrations on a new database: the create migration keeps its old text.
//   3. The migrations run up, down, and up again on SQLite with rows
//      (`runtime.rb`). Without the gems the run is skipped; REQUIRE_RAILS=1
//      makes it mandatory.

const { cpSync, readFileSync, readdirSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { runWithActiveRecord } = require("./lib/active-record-sqlite");
const { positionCases } = require("./lib/position-cases");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "fixtures", "rails_migration_keys");
const sourceDir = join(fixtureRoot, "src_haxe");
const workRoot = join(root, "test", ".generated", "rails_migration_keys");
const strictDefine = "reflaxe_ruby_strict_migration_keys";
// The number of `check` and `raises` calls that runtime.rb runs.
const expectedRuntimeChecks = 21;

rmSync(workRoot, { force: true, recursive: true });

const { errors, warnings } = JSON.parse(readFileSync(join(fixtureRoot, "cases.json"), "utf8"));
const cases = positionCases({ sourceDir, workRoot });
const out = cases.compileValid();
for (const testCase of errors) cases.expect(testCase, { fails: true });
for (const testCase of warnings) {
  cases.expect(testCase, { fails: false, tag: "Warning : [RHX2047] " });
  cases.expect(testCase, { fails: true, tag: "[RHX2047] ", defines: [strictDefine] });
}

// Each repair is what an author wrote for a release that made the wrong key.
const ownerKey = 'AddForeignKey("posts", "users", {column: "owner_id", name: "fk_posts_owner"})';
const replacedOwnerKey = `RemoveForeignKeyExactly("posts", "users", {column: "owner_id"}, {}),\n\t\t${ownerKey}`;
expectCreateLines("a later migration adds the missing key", [ownerKey], [
  "t.integer :owner_id, null: false",
  "t.index :owner_id",
]);
expectCreateLines("a later migration replaces the key to the wrong table", [
  replacedOwnerKey,
  'RemoveForeignKey("posts", "parents")',
  'AddForeignKey("posts", "posts", {column: "parent_id"})',
], ["t.references :owner, null: false, foreign_key: { to_table: :users }", "t.references :parent, foreign_key: true"]);
expectCreateLines("a later migration adds the right key next to the wrong one", [
  replacedOwnerKey,
  'AddForeignKey("posts", "posts", {column: "parent_id"})',
], ["t.references :parent"]);
// The repair that docs/railshx-generator-workflows.md gives after an upgrade.
expectCreateLines("the repair of the user guide", [
  'Reversible([RemoveForeignKeyIfExists("posts", "parents")], [])',
  'AddForeignKey("posts", "posts", {column: "parent_id"})',
  'AddForeignKey("posts", "users", {column: "owner_id"})',
], ["t.integer :owner_id, null: false", "t.references :parent"]);
expectCreateLines("a later migration adds the index", [
  replacedOwnerKey,
  'AddIndex("posts", "owner_id", {})',
], ["t.references :owner, null: false, index: false, foreign_key: { to_table: :users }"], (post) => post.replace("@:railsColumn({index: true})\n\tpublic var ownerId", "@:railsColumn\n\tpublic var ownerId"));

if (cases.failures.length > 0) fail(cases.failures.join("\n  "));

const checks = runWithActiveRecord({ workRoot, args: [join(fixtureRoot, "runtime.rb"), out], expectedChecks: expectedRuntimeChecks, fail });
const runtime = checks === null ? "runtime skipped: ActiveRecord/SQLite is unavailable, set REQUIRE_RAILS=1 to require it" : `${checks} runtime checks`;
console.log(`[rails-migration-keys] OK (${errors.length} errors, ${warnings.length} warnings, 5 repaired apps, ${runtime})`);

/** Compiles the fixture with `operations` as the last migration and checks lines of the create migration. */
function expectCreateLines(name, operations, lines, editPost = (post) => post) {
  const id = name.replaceAll(" ", "_");
  const caseDir = join(workRoot, id);
  cpSync(sourceDir, caseDir, { recursive: true });
  const migration = join(caseDir, "migrations", "NameOwnerForeignKey.hx");
  const source = readFileSync(migration, "utf8");
  // `parents` never existed: the check of the old release accepted it only as an external table.
  writeFileSync(migration, source
    .replace(replacedOwnerKey, () => operations.join(",\n\t\t"))
    .replace('version: "7.1",', 'version: "7.1",\n\texternalTables: ["parents"],'));
  const post = join(caseDir, "models", "Post.hx");
  writeFileSync(post, editPost(readFileSync(post, "utf8")));
  const variant = positionCases({ sourceDir: caseDir, workRoot: join(workRoot, `${id}_out`) });
  const directory = join(variant.compileValid(), "db", "migrate");
  cases.failures.push(...variant.failures);
  if (variant.failures.length > 0) return;
  const created = readFileSync(join(directory, readdirSync(directory).find((file) => file.endsWith("_create_blog.rb"))), "utf8");
  for (const line of lines) {
    if (!created.includes(`      ${line}\n`)) cases.failures.push(`${name}: the create migration has no line ${line}\n${created}`);
  }
}

function fail(message) {
  console.error(`[rails-migration-keys] ${message}`);
  process.exit(1);
}

#!/usr/bin/env node

"use strict";

const { mkdtempSync, readFileSync, rmSync } = require("node:fs");
const { tmpdir } = require("node:os");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { loadManifest, selectForPaths } = require("./change-impact-selector.js");

const root = resolve(__dirname, "..", "..");
const packageJson = JSON.parse(readFileSync(resolve(root, "package.json"), "utf8"));
const manifest = loadManifest();
const expectedSurfaces = [
  "compiler-conformance",
  "ruby-runtime-stdlib",
  "ruby-native-gem-package",
  "upstream-provenance",
  "examples-downstream",
];

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function assertThrows(callback, message) {
  let threw = false;
  try { callback(); } catch { threw = true; }
  assert(threw, message);
}

function ids(selection) {
  return new Set(selection.selected.map((shard) => shard.id));
}

assert(manifest.schemaVersion === 1 && manifest.mode === "observe-only", "selector manifest contract changed");
assert(JSON.stringify(manifest.productSurfaces) === JSON.stringify(expectedSurfaces), "claim-bearing product surfaces drifted");
assert(new Set(manifest.shards.map((shard) => shard.id)).size === manifest.shards.length, "duplicate shard id");
const knownShardIds = new Set(manifest.shards.map((shard) => shard.id));
for (const id of [...manifest.alwaysRun, ...manifest.fullBackstop]) assert(knownShardIds.has(id), `manifest references unknown shard ${id}`);
for (const rule of manifest.rules) {
  assert(Array.isArray(rule.owners) && rule.owners.length > 0, `rule ${rule.id} lacks a semantic owner`);
  assert(Array.isArray(rule.surfaces), `rule ${rule.id} lacks product surfaces`);
  for (const surface of rule.surfaces) assert(expectedSurfaces.includes(surface), `rule ${rule.id} references unknown surface ${surface}`);
  for (const id of rule.select ?? []) assert(knownShardIds.has(id), `rule ${rule.id} references unknown shard ${id}`);
}
for (const shard of manifest.shards) {
  assert(shard.localCommand && shard.remoteOwner && shard.ring, `shard ${shard.id} lacks an executable ownership contract`);
  assert(Number.isInteger(shard.timeoutSeconds) && shard.timeoutSeconds > 0, `shard ${shard.id} lacks a positive timeout`);
  for (const script of shard.localScripts) assert(packageJson.scripts[script], `shard ${shard.id} references missing npm script ${script}`);
  for (const surface of shard.surfaces) assert(expectedSurfaces.includes(surface), `shard ${shard.id} references unknown surface ${surface}`);
}
for (const remoteOwner of [
  "Haxe formatter",
  "Node.js compatibility",
  "Test shards on Ruby 3.3/3.4/4.0",
  "Interpreter-vs-Ruby differential",
  "RailsHx runtime integration",
  "RailsHx migrations on SQLite, PostgreSQL, and MySQL",
  "RailsHx browser sentinel",
  "RailsHx production dogfood",
  "Release contracts",
  "Locked dependency + secret audit",
]) {
  assert(manifest.shards.some((shard) => shard.remoteOwner === remoteOwner), `hosted shard lacks local command: ${remoteOwner}`);
}

// The parity gate, its fixtures and the lifecycle test that copies a fixture
// own the same two lanes and claim nothing about Rails or the examples.
for (const path of [
  "scripts/ci/warm-server-parity.js",
  "scripts/ci/editor-requests-smoke.js",
  "scripts/ci/no-output-smoke.js",
  "test/warm_server_parity/pure/Main.hx",
  "test/compile_server_test.rb",
]) {
  const compileServer = selectForPaths(manifest, [path]);
  assert(
    !compileServer.fullFallback && ids(compileServer).has("compile-server") && ids(compileServer).size === 3,
    `${path} lost its compile-server owner, or borrowed evidence from another surface`
  );
}

const documentation = selectForPaths(manifest, ["docs/development.md"]);
assert(!documentation.fullFallback, "ordinary documentation unexpectedly selected full");
assert(ids(documentation).has("agent-canary") && ids(documentation).has("selector-contract"), "central sentinels were omitted");
assert(ids(documentation).has("release-contracts"), "documentation omitted the release-contracts check that reads it");
assert(ids(documentation).has("docs-diagnostics"), "a document can change a quoted message but did not select its check");
assert(ids(documentation).size === 4, "documentation selected unrelated behavior evidence");

// scripts/ci/release-contracts-check.js reads current prose: the safety prose
// pins (README.md, SECURITY.md, SUPPORT.md, files under docs/, and
// vendor/reflaxe/PATCHES.md), the em-dash style rule (README.md, prd.md, and
// docs/**/*.md), the Rails and Prism versions that README.md, prd.md,
// SECURITY.md, SUPPORT.md, and docs/ state, and the workflow paths that
// AGENTS.md and the current docs name. A change to any of these files alone
// must select that shard. docs/ and README.md select it through the
// documentation rule; the other files have no focused owner and select it
// through the full backstop.
for (const path of [
  "README.md",
  "docs/getting-started.md",
  "docs/railshx-turbo-guide.md",
  "docs/reviews/2026-11-29-full-review.md",
  "prd.md",
  "SECURITY.md",
  "SUPPORT.md",
  "AGENTS.md",
  "vendor/reflaxe/PATCHES.md",
]) {
  assert(ids(selectForPaths(manifest, [path])).has("release-contracts"), `${path} can fail release contracts but did not select them`);
}
const beadsOnly = selectForPaths(manifest, [".beads/issues.jsonl"]);
assert(
  !beadsOnly.fullFallback && !ids(beadsOnly).has("release-contracts") && ids(beadsOnly).size === 2,
  "Bead bookkeeping alone borrowed release or behavior evidence"
);
const unavailableDiff = selectForPaths(manifest, []);
assert(unavailableDiff.fullFallback, "missing or unreadable Git diff did not fail safely to full");

const trackedImplementation = selectForPaths(manifest, [
  ".beads/issues.jsonl",
  "src/reflaxe/ruby/rails/RailsArtifactPlanner.hx",
]);
assert(!trackedImplementation.fullFallback && ids(trackedImplementation).has("rails-runtime"), "Bead bookkeeping hid the implementation owner");

const rails = selectForPaths(manifest, ["src/reflaxe/ruby/rails/RailsArtifactPlanner.hx"]);
assert(
  !rails.fullFallback && ids(rails).has("rails-runtime") && ids(rails).has("rails-generators") && ids(rails).has("examples"),
  "Rails owner mapping drifted"
);
assert(!ids(rails).has("rails-browser"), "Rails compiler change borrowed browser evidence without a browser owner");

const migrationInventory = selectForPaths(manifest, ["lib/hxruby/generators/migration_inventory.rb"]);
assert(
  !migrationInventory.fullFallback && ids(migrationInventory).has("rails-generators") &&
    !ids(migrationInventory).has("examples") && !ids(migrationInventory).has("rails-runtime"),
  "migration inventory borrowed evidence from another product surface"
);

// The SQLite parity gate in the Rails runtime lane runs the dry-run translation
// against the original migrations, so that lane owns translation changes too.
const migrationDryRun = selectForPaths(manifest, ["lib/hxruby/generators/migration_adoption_dry_run.rb"]);
assert(
  !migrationDryRun.fullFallback && ids(migrationDryRun).has("rails-generators") &&
    ids(migrationDryRun).has("rails-runtime") && !ids(migrationDryRun).has("examples"),
  "migration dry-run lost its static or SQLite parity owner, or borrowed example evidence"
);

// The ownership transfer is generator code with its own crash and recovery
// tests; it does not change what the SQLite parity gate runs.
const migrationTransfer = selectForPaths(manifest, ["lib/hxruby/generators/migration_ownership_transfer.rb"]);
assert(
  !migrationTransfer.fullFallback && ids(migrationTransfer).has("rails-generators") && !ids(migrationTransfer).has("examples"),
  "migration ownership transfer lost its generator owner, or borrowed example evidence"
);

// The rewrite review of a transferred migration and the SQLite machinery it
// shares with the parity gate run in that gate with the reference bundle, so
// the Rails runtime lane owns them next to their generator tests.
const migrationReview = selectForPaths(manifest, [
  "lib/hxruby/generators/migration_rewrite_review.rb",
  "lib/hxruby/generators/migration_sqlite_parity.rb",
]);
assert(
  !migrationReview.fullFallback && ids(migrationReview).has("rails-generators") &&
    ids(migrationReview).has("rails-runtime") && !ids(migrationReview).has("examples"),
  "migration rewrite review lost its static or SQLite parity owner, or borrowed example evidence"
);

const migrationParity = selectForPaths(manifest, [
  "scripts/ci/migration-adoption-sqlite-parity.rb",
  "test/fixtures/migration_adoption_sqlite_parity/migrations/adopted/20260824000000_add_status_to_widgets.rb",
]);
assert(
  !migrationParity.fullFallback && ids(migrationParity).has("rails-runtime") && !ids(migrationParity).has("examples"),
  "migration adoption parity gate lost its Rails runtime owner"
);

// The scenario table runs on three databases, and the migration lowering is
// what it compares with hand-written Rails.
for (const path of [
  "scripts/ci/migration-database-parity.rb",
  "test/fixtures/migration_database_parity/scenarios.rb",
  "src/reflaxe/ruby/rails/RailsMigrationsCompiler.hx",
]) {
  const databases = selectForPaths(manifest, [path]);
  assert(!databases.fullFallback && ids(databases).has("migration-databases"), `${path} lost its database owner`);
}

// `test:rails-runtime` runs the model contract smokes, so a change to one of
// them needs no full fallback.
const railsModelContracts = selectForPaths(manifest, [
  "scripts/ci/rails-owned-model-smoke.js",
  "test/fixtures/rails_owned_model/src_haxe/models/Post.hx",
  "test/fixtures/rails_association_options/cases.json",
  "scripts/ci/rails-typed-queries-smoke.js",
  "test/fixtures/rails_typed_queries/cases.json",
  "scripts/ci/rails-migration-keys-smoke.js",
  "scripts/ci/lib/active-record-sqlite.js",
  "test/fixtures/rails_migration_keys/runtime.rb",
  "scripts/ci/rails-migration-models-smoke.js",
  "test/fixtures/rails_migration_models/runtime.rb",
]);
assert(!railsModelContracts.fullFallback && ids(railsModelContracts).has("rails-runtime"), "Rails-owned model smoke lost its Rails owner");

// A fixture or a generator test selects the lanes that read it, not the full suite.
for (const [path, ...shards] of [
  ["test/fixtures/negative/rails_tests/params_wrong_type/Main.hx", "compile-output"],
  ["test/fixtures/rails_view_values/src_haxe/Main.hx", "compile-output", "rails-runtime"],
  ["test/fixtures/rails_model_columns/runtime.rb", "compile-output", "rails-runtime"],
  ["test/fixtures/rails_test_helpers/src_haxe/Main.hx", "compile-output", "rails-runtime"],
  ["test/fixtures/rails_form_choices/runtime.rb", "examples", "compile-output", "scaffold-generators", "rails-generators", "rails-runtime", "docs-diagnostics"],
  ["test/generators/field_test.rb", "scaffold-generators"],
  ["scripts/ci/scaffold-cli-smoke.js", "scaffold-generators"],
  ["scripts/ci/scaffold-browser.js", "examples", "rails-runtime", "rails-browser"],
  ["scripts/ci/todoapp-production-browser.js", "examples", "rails-runtime", "rails-browser"],
]) {
  const selection = selectForPaths(manifest, [path]);
  assert(!selection.fullFallback, `${path} has no owner`);
  const focused = [...ids(selection)].filter((id) => !manifest.alwaysRun.includes(id)).sort();
  assert(focused.join() === shards.sort().join(), `${path} selected ${focused.join(", ")}, expected ${shards.join(", ")}`);
}

const browser = selectForPaths(manifest, ["examples/todoapp_rails/src/client/Main.hx"]);
assert(ids(browser).has("rails-browser") && ids(browser).has("rails-runtime"), "browser vertical owner mapping drifted");

for (const path of [
  "src/reflaxe/ruby/compiler/RubyCompiler.hx",
  "runtime/hxruby/Runtime.rb",
  "std/ruby/_std/Date.hx",
  "package-lock.json",
  ".github/workflows/ci.yml",
  "test/change-impact-ownership.json",
  "scripts/ci/test-shards.json",
  "scripts/ci/run-test-shard.js",
  "unowned/new-surface.txt",
]) {
  const selection = selectForPaths(manifest, [path]);
  assert(selection.fullFallback, `${path} did not fail safely to full`);
  for (const id of manifest.fullBackstop) assert(ids(selection).has(id), `${path} omitted full backstop ${id}`);
}

const miss = selectForPaths(manifest, ["docs/development.md"], ["rails-browser"]);
assert(miss.selectorMisses.length === 1 && miss.selectorMisses[0].id === "rails-browser", "omitted failure was not reported as a selector miss");
const selectedFailure = selectForPaths(manifest, ["examples/todoapp_rails/src/client/Main.hx"], ["rails-browser"]);
assert(selectedFailure.selectorMisses.length === 0, "selected failure was incorrectly reported as a miss");
assertThrows(() => selectForPaths(manifest, ["docs/development.md"], ["not-a-shard"]), "unknown observed shard did not fail closed");

const temporaryRoot = mkdtempSync(join(tmpdir(), "rubyhx-change-impact."));
try {
  const reportPath = join(temporaryRoot, "report.json");
  const cli = spawnSync(process.execPath, [
    resolve(root, "scripts", "ci", "change-impact-selector.js"),
    "--path",
    "docs/development.md",
    "--observed-failure",
    "rails-browser",
    "--report",
    reportPath,
  ], { cwd: root, encoding: "utf8" });
  assert(cli.status === 0, `explain CLI failed: ${cli.stderr}`);
  assert(cli.stdout.includes("PATH docs/development.md: focused (documentation-release-prose; owners=documentation-and-release-prose; surfaces=none)"), "explain CLI omitted the semantic-owner decision");
  assert(cli.stdout.includes("MISS rails-browser"), "explain CLI omitted the selector miss");
  const report = JSON.parse(readFileSync(reportPath, "utf8"));
  assert(report.mode === "observe-only" && report.selectorMisses.length === 1, "explain report contract drifted");
  assert(Number.isInteger(report.durationMs) && report.durationMs >= 0, "explain report omitted timing");
} finally {
  rmSync(temporaryRoot, { recursive: true, force: true });
}

console.log("[change-impact-selector-check] OK: ownership, fallback, explain, and miss contracts are intact");

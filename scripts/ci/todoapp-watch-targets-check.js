#!/usr/bin/env node

"use strict";

/**
 * Target rule of the repository todoapp watcher
 * (`scripts/rails/lib/watch-targets.js`), run by `npm run test:development-watcher`.
 *
 * Why a unit check: the rule decides which of the two Haxe targets (the Ruby
 * server and the Genes client) an edit rebuilds. A wrong "no" leaves stale
 * output with no error, and the watcher has no other automated lane: running
 * it needs a cold todoapp compile. `test/development_watcher_test.rb` checks
 * the same rule in the packaged Ruby watcher.
 */

const assert = require("node:assert/strict");
const { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { tmpdir } = require("node:os");
const { affectedTargets, dependencyDumpArgs, diffSnapshots, readBaseline, readDependencyDump, saveBaseline } = require("../rails/lib/watch-targets");

const app = "/repo/examples/todoapp_rails/src";
const compiler = "/repo/src";
const std = "/repo/std";
const file = (path) => `${app}/${path}`;
const none = { added: [], changed: [], removed: [] };

function targets({ serverDeps = [file("controllers/TodosController.hx"), file("shared/TodoHooks.hx")], clientDeps = [file("client/TodoClient.hx"), file("shared/TodoHooks.hx"), `${std}/rails/turbo/Turbo.hx`] } = {}) {
  return [
    { name: "server", roots: [compiler, std, app], trustedRoot: app, dependencies: serverDeps && new Set(serverDeps) },
    { name: "client", roots: [app, std, "/repo/examples/todoapp_rails/build-client.hxml"], trustedRoot: app, dependencies: clientDeps && new Set(clientDeps) },
  ];
}

const cases = [
  ["a controller rebuilds only the server", { ...none, changed: [file("controllers/TodosController.hx")] }, targets(), ["server"]],
  ["a client module rebuilds only the client", { ...none, changed: [file("client/TodoClient.hx")] }, targets(), ["client"]],
  ["a shared module rebuilds both", { ...none, changed: [file("shared/TodoHooks.hx")] }, targets(), ["server", "client"]],
  ["a module that no target reads rebuilds nothing", { ...none, changed: [file("e2e_haxe/TodoappBrowserSpec.hx")] }, targets(), []],
  ["a removed module rebuilds the targets that read it", { ...none, removed: [file("client/TodoClient.hx")] }, targets(), ["client"]],
  ["an added module rebuilds every target that watches it", { ...none, added: [file("models/Invoice.hx")] }, targets(), ["server", "client"]],
  ["an added compiler module rebuilds only the server", { ...none, added: [`${compiler}/reflaxe/ruby/New.hx`] }, targets(), ["server"]],
  ["a data file rebuilds every target that watches it", { ...none, changed: [file("data/schema.json")] }, targets(), ["server", "client"]],
  ["the client build file rebuilds only the client", { ...none, changed: ["/repo/examples/todoapp_rails/build-client.hxml"] }, targets(), ["client"]],
  // A warm dump can miss a macro module, so both served targets rebuild for every module of their libraries.
  ["a std macro rebuilds both", { ...none, changed: [`${std}/rails/macros/ModelMacro.hx`] }, targets(), ["server", "client"]],
  ["a compiler module rebuilds only the server", { ...none, changed: [`${compiler}/reflaxe/ruby/Old.hx`] }, targets(), ["server"]],
  ["a client std module rebuilds both", { ...none, changed: [`${std}/rails/turbo/Turbo.hx`] }, targets(), ["server", "client"]],
  ["a target with no dependency set rebuilds for every change", { ...none, changed: [file("e2e_haxe/TodoappBrowserSpec.hx")] }, targets({ clientDeps: null }), ["client"]],
];

for (const [label, changes, list, expected] of cases) {
  assert.deepEqual(affectedTargets(changes, list), expected, label);
}

const before = new Map([["/a.hx", "1:10"], ["/b.hx", "1:10"], ["/c.hx", "1:10"]]);
const after = new Map([["/a.hx", "2:10"], ["/c.hx", "1:10"], ["/d.hx", "1:10"]]);
assert.deepEqual(diffSnapshots(before, after), { added: ["/d.hx"], changed: ["/a.hx"], removed: ["/b.hx"] });

const work = mkdtempSync(join(tmpdir(), "todoapp-watch-targets."));
try {
  const dump = join(work, "deps");
  assert.equal(readDependencyDump(dump, work), null, "no dump directory");
  mkdirSync(join(dump, "js"), { recursive: true });
  mkdirSync(join(dump, "macro"), { recursive: true });
  writeFileSync(join(dump, "js", "dependencies.dump"), "/abs/Main.hx:\n\t/abs/Dep.hx\nrel/Other.hx:\n");
  writeFileSync(join(dump, "macro", "dependencies.dump"), "/abs/Macro.hx:\n");
  assert.deepEqual([...readDependencyDump(dump, work)].sort(), ["/abs/Dep.hx", "/abs/Macro.hx", "/abs/Main.hx", join(work, "rel", "Other.hx")]);
  assert.deepEqual(dependencyDumpArgs(dump), ["-D", "dump-dependencies", "-D", `dump_path=${dump}`]);

  // `rake todoapp:dev`: `prepare` saves the snapshot, the watcher reads it.
  const baseline = join(work, "session", "baseline.json");
  assert.equal(readBaseline(baseline), null, "no baseline");
  saveBaseline(baseline, before);
  assert.deepEqual(diffSnapshots(readBaseline(baseline), after), diffSnapshots(before, after), "the baseline survives the handoff");
  for (const damaged of ["", '[["/a.hx",', "{}", '["/a.hx"]']) {
    writeFileSync(baseline, damaged);
    assert.equal(readBaseline(baseline), null, `damaged baseline ${JSON.stringify(damaged)}`);
  }
  // The dev session's `prepare` must save it before the first compile.
  const todoapp = readFileSync(join(__dirname, "..", "rails", "todoapp.js"), "utf8");
  assert.match(todoapp, /function compileAndMaterialize\(\) \{[^}]*saveBaseline\(watchBaselinePath\(\), snapshot\(\)\);\s*\}\s*compileHaxe\(\);/);
} finally {
  rmSync(work, { force: true, recursive: true });
}

console.log(`[todoapp-watch-targets] ${cases.length} target cases, the snapshot diff, the dump reader and the baseline handoff passed.`);

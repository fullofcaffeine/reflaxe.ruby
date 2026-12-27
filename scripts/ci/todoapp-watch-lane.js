#!/usr/bin/env node

"use strict";

/**
 * The repository todoapp watcher from start to stop, run by
 * `npm run test:development-watcher`.
 *
 * Why: `node scripts/rails/todoapp.js watch` starts, adopts and stops two Haxe
 * servers and copies their output into the Rails app. Its rules have unit
 * checks (`todoapp-watch-targets-check.js`, `test/compile_server_test.rb`), but
 * no check ran the script itself.
 *
 * What it does, in a copy of the todoapp so that no other test reads an edited
 * source: it starts the watcher and saves files as an app author does. An edit
 * must reach the Rails app through the server that is running, a compile with a
 * type error must keep the files of the last good one, and a killed server must
 * be replaced. A second session then builds with `compile`, and the watcher
 * adopts its servers. No server may be left at the end.
 *
 * It prints the time from each save to the end of the rebuild. These times are
 * for a reader (docs/performance.md). They have no limit.
 */

const assert = require("node:assert/strict");
const { spawn, spawnSync } = require("node:child_process");
const { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, symlinkSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");
const work = join(root, "test", ".generated", `todoapp_watch-${process.pid}`);
const app = join(work, "examples", "todoapp_rails");
const rails = join(app, "build", "rails");
const script = join(work, "scripts", "rails", "todoapp.js");
const timeoutMs = Number(process.env.HXRUBY_WATCH_LANE_TIMEOUT_MS ?? 300_000);
const env = { ...process.env };
for (const name of Object.keys(env)) {
  if (name.startsWith("HXRUBY_WATCH") || name.startsWith("HXRUBY_COMPILE_SERVER") || name === "HXRUBY_SERVER") delete env[name];
}

let watcher = null;
let output = "";

// Also when the check stops early: a server that nobody owns would stay.
process.on("exit", cleanUp);
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, () => process.exit(1));

main().then(() => {
  console.log("[todoapp-watch] ok");
}, (error) => {
  console.error(output.split("\n").slice(-60).join("\n"));
  console.error(`[todoapp-watch] ${error.stack ?? error}`);
  process.exit(1);
});

async function main() {
  prepareCopy();
  startWatcher(env);
  await rebuilt("the first build", 0, "Watching Haxe/RailsHx sources", Date.now());
  assert.match(output, /rebuilt server, client in \d+ ms/);
  const first = servers();
  assert.equal(first.length, 2, "one server for each target");

  const view = generated("todos", "_list.html.erb");
  await save("a view", "views/TodoListView.hx", 'class="todo-list-frame"', 'class="todo-list-frame" data-watch="view"', "rebuilt server in");
  assert.match(readFileSync(view, "utf8"), /data-watch="view"/);
  await save("a controller", "controllers/TodosController.hx", "public function index", "public function watchProbe():Void {}\n\n\tpublic function index", "rebuilt server in");
  assert.match(readFileSync(join(rails, "app", "controllers", "todos_controller.rb"), "utf8"), /def watch_probe/);
  await save("a model", "models/Todo.hx", "class Todo ", "class Todo /* saved */ ", "rebuilt server");
  await save("a file that both targets read", "shared/TodoHooks.hx", '"railshx-todo-list"', '"railshx-todo-list-2"', "rebuilt server, client in");
  assert.match(readFileSync(view, "utf8"), /railshx-todo-list-2/, "the view has the new text of the constant");
  await save("the client", "client/TodoClient.hx", "class TodoClient ", "class TodoClient /* saved */ ", "rebuilt client in");
  assert.deepEqual(servers(), first, "every rebuild used the first two servers");

  const before = readFileSync(view, "utf8");
  await save("a view with a type error", "views/TodoListView.hx", 'data-watch="view"', "data-watch=${missing}", "haxe failed with status");
  assert.match(output, /Unknown identifier : missing/);
  assert.equal(readFileSync(view, "utf8"), before, "a failed compile keeps the Rails files");
  await save("the correction", "views/TodoListView.hx", "data-watch=${missing}", 'data-watch="corrected"', "rebuilt server in");
  assert.match(readFileSync(view, "utf8"), /data-watch="corrected"/);

  process.kill(servers().find((server) => server.name === "server").pid, "SIGKILL");
  await save("a view after its server died", "views/TodoListView.hx", 'data-watch="corrected"', 'data-watch="restarted"', "rebuilt server in");
  assert.match(readFileSync(view, "utf8"), /data-watch="restarted"/);
  await stopWatcher();
  assert.equal(liveServers(first).length, 0, "the watcher stopped its servers");

  // `rake todoapp:dev`: a build in the same session, then the watcher.
  const session = { ...env, HXRUBY_COMPILE_SERVER_SESSION: `watch-lane-${process.pid}` };
  const build = spawnSync(process.execPath, [script, "compile"], { cwd: work, env: session, encoding: "utf8", timeout: timeoutMs });
  assert.equal(build.status, 0, build.stdout + build.stderr);
  const warmed = servers();
  assert.equal(warmed.length, 2);
  startWatcher({ ...session, HXRUBY_WATCH_SKIP_INITIAL: "1" });
  await rebuilt("the start after a build", 0, "Watching Haxe/RailsHx sources", Date.now());
  assert.doesNotMatch(output, /rebuilt/, "the watcher does not build again");
  await save("a view in the second session", "views/TodoListView.hx", 'data-watch="restarted"', 'data-watch="adopted"', "rebuilt server in");
  assert.match(readFileSync(view, "utf8"), /data-watch="adopted"/);
  assert.deepEqual(servers(), warmed, "the watcher adopted the servers of the build");
  await stopWatcher();
  assert.equal(liveServers(warmed).length, 0, "the second watcher stopped its servers");
}

// The script finds the repository from its own path, so the copy has its own
// `scripts/` and app. The rest are links, except for the generated directories.
function prepareCopy() {
  rmSync(work, { force: true, recursive: true });
  mkdirSync(join(work, "examples"), { recursive: true });
  const generatedDirectories = ["build", "tmp"].map((name) => join(root, "examples", "todoapp_rails", name));
  cpSync(join(root, "examples", "todoapp_rails"), app, { recursive: true, filter: (path) => !generatedDirectories.includes(path) });
  cpSync(join(root, "scripts"), join(work, "scripts"), { recursive: true });
  for (const name of [".haxerc", "haxe_libraries", "lib", "node_modules", "package.json", "runtime", "src", "std", "vendor"]) {
    symlinkSync(join(root, name), join(work, name));
  }
}

function startWatcher(environment) {
  output = "";
  watcher = spawn(process.execPath, [script, "watch"], { cwd: work, env: environment, stdio: ["ignore", "pipe", "pipe"] });
  watcher.stdout.on("data", (chunk) => { output += chunk; });
  watcher.stderr.on("data", (chunk) => { output += chunk; });
}

function stopWatcher() {
  return new Promise((resolvePromise) => {
    watcher.once("exit", () => { watcher = null; resolvePromise(); });
    watcher.kill("SIGTERM");
  });
}

async function save(label, file, from, to, done) {
  const path = join(app, "src", file);
  const source = readFileSync(path, "utf8");
  assert.ok(source.includes(from), `${file} has no ${JSON.stringify(from)}`);
  const seen = output.length;
  const started = Date.now();
  writeFileSync(path, source.replace(from, () => to));
  await rebuilt(label, seen, done, started);
}

async function rebuilt(label, seen, text, started) {
  while (!output.slice(seen).includes(text)) {
    if (watcher.exitCode !== null) throw new Error(`the watcher stopped before the end of: ${label}`);
    if (Date.now() - started > timeoutMs) throw new Error(`no ${JSON.stringify(text)} in ${timeoutMs} ms after: ${label}`);
    await new Promise((resolvePromise) => setTimeout(resolvePromise, 10));
  }
  console.log(`[todoapp-watch] ${label}: ${Date.now() - started} ms`);
}

function generated(directory, name) {
  const path = join(rails, "app", "views", directory, name);
  assert.ok(existsSync(path), `${path} does not exist`);
  return path;
}

/** The recorded servers of the copy, by target name. */
function servers() {
  const directory = join(app, "tmp", "hxruby");
  return (existsSync(directory) ? readdirSync(directory) : []).filter((name) => /^compile-server.*\.json$/.test(name)).sort()
    .map((name) => JSON.parse(readFileSync(join(directory, name), "utf8"))).map(({ name, pid }) => ({ name, pid }));
}

function liveServers(list) {
  return list.filter(({ pid }) => {
    try {
      process.kill(pid, 0);
      return true;
    } catch {
      return false;
    }
  });
}

function cleanUp() {
  watcher?.kill("SIGTERM");
  if (existsSync(script)) spawnSync(process.execPath, [script, "stop-server"], { cwd: work, env, stdio: "ignore" });
  rmSync(work, { force: true, recursive: true });
}

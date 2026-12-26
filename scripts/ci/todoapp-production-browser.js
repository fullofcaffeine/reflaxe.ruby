#!/usr/bin/env node

// The todoapp in a real browser as it is deployed (haxe_ruby-99t1.15).
//
// `test:todoapp-playwright` runs against the development server, and `test:todoapp-production` builds
// the assets without loading them. In production the importmap points at digested files, eager loading
// is on, and Rails compiles no asset on request. A client module that imports a relative path works in
// development and is a 404 here.
//
// The app runs as a copy, so that `public/assets` of this gate cannot reach the development lanes.

const { cpSync, existsSync, rmSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { startRailsServer } = require("./lib/rails-browser-server");

const root = resolve(__dirname, "..", "..");
const sourceApp = join(root, "examples", "todoapp_rails", "build", "rails");
const appDir = join(root, "test", ".generated", "todoapp_production_browser");
const env = {
  ...process.env,
  BUNDLE_GEMFILE: join(sourceApp, "Gemfile"),
  RAILS_ENV: "production",
  SECRET_KEY_BASE_DUMMY: "1",
};
// Specs of todoapp.spec.ts: the page with its assets, the Haxe client, a Turbo form, and Turbo Streams over the cable.
const specs = [
  "renders the typed RailsHx todo page through real browser assets",
  "uses typed Haxe client behavior for same-page Rails links",
  "handles importmap-backed Rails form flows",
  "posts a typed RailsHx room note through Turbo-backed Haxe client hooks",
];
// Local state of the source app, which a deployed app does not have.
const localState = /^(?:\.bundle|log|tmp|storage|vendor\/bundle|public\/assets|db\/.*\.sqlite3.*)(?:\/|$)/;
let server = null;

main().catch((error) => {
  console.error(`[todoapp-production-browser] ${error.message}`);
  if (server !== null) console.error(server.log());
  server?.stop();
  process.exit(1);
});

async function main() {
  run(process.execPath, [join(root, "scripts", "rails", "todoapp.js"), "compile"], { env: process.env });
  rmSync(appDir, { force: true, recursive: true });
  cpSync(sourceApp, appDir, { recursive: true, filter: (path) => !localState.test(relative(sourceApp, path)) });
  if (run("bundle", ["check"], { allowFailure: true }).status !== 0) run("bundle", ["install"]);
  run("bundle", ["exec", "ruby", "bin/rails", "db:prepare", "assets:precompile"]);

  server = await startRailsServer({ appDir, env, path: "/users/sign_in" });
  const modules = await checkImportmap(server.baseUrl);
  const result = run(join(root, "node_modules", ".bin", "playwright"), [
    "test", "examples/todoapp_rails/src/e2e/todoapp.spec.ts", "--workers=1", "--grep", specs.join("|"),
  ], { allowFailure: true, cwd: root, env: { ...process.env, BASE_URL: server.baseUrl } });
  process.stdout.write(result.stdout);
  if (result.status !== 0) throw new Error(`the browser test failed.\n${result.stderr}`);
  // A renamed spec would leave the pattern without a match.
  if (!result.stdout.includes(`${specs.length} passed`)) throw new Error(`expected ${specs.length} specs to pass.`);
  server.stop();
  console.log(`[todoapp-production-browser] OK: ${modules} digested modules, ${specs.length} browser specs`);
}

/** Every module of the importmap must be a digested file that the server has. */
async function checkImportmap(baseUrl) {
  const html = await (await fetch(`${baseUrl}/users/sign_in`)).text();
  const json = html.match(/<script type="importmap"[^>]*>([\s\S]*?)<\/script>/)?.[1];
  if (json === undefined) throw new Error("the page has no importmap.");
  const { imports } = JSON.parse(json);
  if (imports["railshx/todo_client"] === undefined) throw new Error("the importmap does not have the Haxe client.");
  for (const [name, path] of Object.entries(imports)) {
    if (!/-[0-9a-f]{8,}\.js$/.test(path)) throw new Error(`${name} has no digest: ${path}`);
    const response = await fetch(new URL(path, baseUrl));
    if (!response.ok) throw new Error(`${name} is HTTP ${response.status}: ${path}`);
  }
  return Object.keys(imports).length;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: options.cwd ?? (command === "bundle" && existsSync(appDir) ? appDir : root), encoding: "utf8", env: options.env ?? env });
  if (result.status !== 0 && !options.allowFailure) {
    throw new Error(`${command} ${args.join(" ")} failed.\n${result.stdout}${result.stderr}`);
  }
  return result;
}

#!/usr/bin/env node

// The typed ActionCable client in a real browser (haxe_ruby-5ef1.20).
//
// scripts/ci/action-cable-smoke.js compiles the client and calls it with a stub.
// A stub cannot show that the browser and the channel agree: the client once sent
// `roomId`, and the channel read `params["room_id"]`. This gate compiles
// examples/action_cable_browser for Ruby, for the browser, and for Playwright,
// starts the application, and runs the Haxe-authored browser test.
//
// The gems are those of the todoapp bundle, and the browser is the one of
// `npm run test:todoapp-playwright`.

const { cpSync, existsSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { startRailsServer } = require("./lib/rails-browser-server");

const root = resolve(__dirname, "..", "..");
const example = join(root, "examples", "action_cable_browser");
// build-client.hxml and build-e2e.hxml write into this directory too.
const appDir = join(root, "test", ".generated", "action_cable_browser");
const gemfile = join(root, "examples", "todoapp_rails", "build", "rails", "Gemfile");
const env = { ...process.env, BUNDLE_GEMFILE: gemfile, RAILS_ENV: "development" };
let server = null;

main().catch((error) => {
  console.error(`[action-cable-browser] ${error.message}`);
  if (server !== null) console.error(server.log());
  server?.stop();
  process.exit(1);
});

async function main() {
  rmSync(appDir, { force: true, recursive: true });
  cpSync(join(example, "rails"), appDir, { recursive: true });
  const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
  run("haxe", [
    "-D", `ruby_output=${appDir}`, "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails", "-D", "reflaxe_ruby_strict_types",
    "-cp", "src", "-cp", join(example, "src"), "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()",
    ...["channels", "controllers", "routes", "views"].flatMap((name) => ["--macro", `include("${name}")`]),
  ]);
  run("haxe", [join(example, "build-client.hxml")]);
  // Rails serves each module under a digest name, so the Rake task of an app makes the same rewrite.
  const rewrite = "require 'hxruby/importmap_imports'; HXRuby::ImportmapImports.rewrite_tree(ARGV[0], 'room')";
  run("ruby", ["-I", join(root, "lib"), "-e", rewrite, join(appDir, "app", "javascript", "room")]);
  run("haxe", [join(example, "build-e2e.hxml")]);
  writeFileSync(join(appDir, "e2e", "package.json"), '{"type": "module"}\n');
  writeFileSync(join(appDir, "e2e", "room.spec.js"), 'import "./room/spec.js";\n');

  if (run("bundle", ["check"], { allowFailure: true }).status !== 0) {
    run("bundle", ["install"]);
  }
  server = await startRailsServer({ appDir, env, path: "/rooms/haxe" });
  const specs = run(join(root, "node_modules", ".bin", "playwright"), ["test", "--config", join(example, "playwright.config.mjs"), "--workers=1"], {
    allowFailure: true,
    env: { ...process.env, BASE_URL: server.baseUrl },
  });
  process.stdout.write(specs.stdout);
  if (specs.status !== 0) {
    throw new Error(`the browser test failed.\n${specs.stderr}`);
  }
  server.stop();
  console.log("[action-cable-browser] OK");
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8", env: options.env ?? env });
  if (result.status !== 0 && !options.allowFailure) {
    throw new Error(`${command} ${args.join(" ")} failed.\n${result.stdout}${result.stderr}`);
  }
  return result;
}

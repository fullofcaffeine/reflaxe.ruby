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
const net = require("node:net");
const { join, resolve } = require("node:path");
const { spawn } = require("node:child_process");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const example = join(root, "examples", "action_cable_browser");
// build-client.hxml and build-e2e.hxml write into this directory too.
const appDir = join(root, "test", ".generated", "action_cable_browser");
const gemfile = join(root, "examples", "todoapp_rails", "build", "rails", "Gemfile");
const env = { ...process.env, BUNDLE_GEMFILE: gemfile, RAILS_ENV: "development" };
let server = null;
let serverLog = "";

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    server?.kill("SIGTERM");
    process.exit(1);
  });
}

main().catch((error) => {
  console.error(`[action-cable-browser] ${error.message}`);
  if (serverLog !== "") console.error(serverLog);
  server?.kill("SIGTERM");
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
  const port = await freePort();
  server = spawn("bundle", ["exec", "puma", "-b", `tcp://127.0.0.1:${port}`, "-t", "1:8", "config.ru"], {
    cwd: appDir, env, stdio: ["ignore", "pipe", "pipe"],
  });
  server.stdout.on("data", (chunk) => (serverLog += chunk));
  server.stderr.on("data", (chunk) => (serverLog += chunk));

  const baseUrl = `http://127.0.0.1:${port}`;
  await ready(`${baseUrl}/rooms/haxe`);
  const specs = run(join(root, "node_modules", ".bin", "playwright"), ["test", "--config", join(example, "playwright.config.mjs"), "--workers=1"], {
    allowFailure: true,
    env: { ...process.env, BASE_URL: baseUrl },
  });
  process.stdout.write(specs.stdout);
  if (specs.status !== 0) {
    throw new Error(`the browser test failed.\n${specs.stderr}`);
  }
  server.kill("SIGTERM");
  console.log("[action-cable-browser] OK");
}

async function ready(url) {
  const deadline = Date.now() + 45_000;
  let last = "no answer";
  while (Date.now() < deadline) {
    if (server.exitCode !== null) throw new Error(`the server stopped with ${server.exitCode}.`);
    try {
      const response = await fetch(url);
      if (response.ok) return;
      last = `HTTP ${response.status}`;
    } catch (error) {
      last = error.message;
    }
    await new Promise((done) => setTimeout(done, 300));
  }
  throw new Error(`${url} was not ready: ${last}.`);
}

function freePort() {
  return new Promise((done, failed) => {
    const probe = net.createServer();
    probe.once("error", failed);
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => done(port));
    });
  });
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8", env: options.env ?? env });
  if (result.status !== 0 && !options.allowFailure) {
    throw new Error(`${command} ${args.join(" ")} failed.\n${result.stdout}${result.stderr}`);
  }
  return result;
}

#!/usr/bin/env node

// Keeps the first-run demo (`npm run hello`, `npm run hello:rails`) working.
// The README and docs/getting-started.md send a newcomer to these commands
// first, and no snapshot covers what the script prints. `test:hello-world`
// owns the hello_world output contract; this smoke only checks that the demo
// compiles, shows the generated file, and runs it.

const { spawnSync } = require("node:child_process");
const { join, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");
const script = join(root, "scripts", "hello.js");

function runDemo(args) {
  const result = spawnSync(process.execPath, [script, ...args], { cwd: root, encoding: "utf8" });
  if (result.status !== 0) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    console.error(`[hello-smoke] node scripts/hello.js ${args.join(" ")} stopped with status ${result.status}`);
    process.exit(result.status ?? 1);
  }
  return result.stdout;
}

function expectIncludes(output, needle, label) {
  if (!output.includes(needle)) {
    process.stdout.write(output);
    console.error(`[hello-smoke] ${label}: expected the output to include ${JSON.stringify(needle)}`);
    process.exit(1);
  }
}

const ruby = runDemo([]);
expectIncludes(ruby, "--- test/.generated/hello/ruby/main.rb ---", "hello file header");
expectIncludes(ruby, "class Main", "hello generated Ruby");
expectIncludes(ruby, "--- output of: ruby test/.generated/hello/ruby/main.rb ---\nHello from reflaxe.ruby\n", "hello program output");

const rails = runDemo(["--rails"]);
expectIncludes(rails, "--- test/.generated/hello/rails/app/controllers/todos_controller.rb ---", "hello:rails file header");
expectIncludes(rails, "class TodosController < ApplicationController", "hello:rails generated controller");

const unknown = spawnSync(process.execPath, [script, "--nope"], { cwd: root, encoding: "utf8" });
if (unknown.status === 0 || !unknown.stderr.includes("Unknown argument: --nope")) {
  console.error("[hello-smoke] an unknown argument must stop with a usage message");
  process.exit(1);
}

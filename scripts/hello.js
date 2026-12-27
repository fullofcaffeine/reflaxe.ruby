#!/usr/bin/env node

// First-run demo for a source checkout: `npm run hello` and `npm run hello:rails`.
//
// `hello` compiles examples/hello_world to Ruby, prints the generated main.rb,
// and runs it. `hello:rails` (the `--rails` flag) compiles the server source of
// the todoapp example and prints one generated Rails controller.
//
// The output goes to test/.generated/hello, which Git ignores. Each run deletes
// and rebuilds its own directory. `npm run test:hello` keeps both paths working.

const { spawnSync } = require("node:child_process");
const { existsSync, readdirSync, readFileSync, rmSync, statSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { todoappSourcesArgs } = require("./rails/lib/todoapp-sources");

const root = resolve(__dirname, "..");
const outputRoot = join(root, "test", ".generated", "hello");

const demos = {
  ruby: {
    label: "examples/hello_world/Main.hx",
    classPath: join(root, "examples", "hello_world"),
    outputDir: join(outputRoot, "ruby"),
    defines: [],
    show: "main.rb",
    entry: ["-main", "Main"],
  },
  rails: {
    label: "examples/todoapp_rails/src (the server source of the reference Rails app)",
    classPath: join(root, "examples", "todoapp_rails", "src"),
    outputDir: join(outputRoot, "rails"),
    defines: ["reflaxe_ruby_rails"],
    show: join("app", "controllers", "todos_controller.rb"),
    entry: todoappSourcesArgs(join(root, "examples", "todoapp_rails", "src")),
  },
};

function fail(lines) {
  for (const line of lines) console.error(`[hello] ${line}`);
  process.exit(1);
}

// npm puts node_modules/.bin on PATH. A direct `node scripts/hello.js` does
// not, so prefer the local lix shim when it is installed.
function haxeCommand() {
  const name = process.platform === "win32" ? "haxe.cmd" : "haxe";
  const local = join(root, "node_modules", ".bin", name);
  return existsSync(local) ? local : "haxe";
}

function countFiles(directory) {
  let count = 0;
  for (const entry of readdirSync(directory)) {
    const path = join(directory, entry);
    if (statSync(path).isDirectory()) count += countFiles(path);
    else count += 1;
  }
  return count;
}

function compile(demo) {
  rmSync(demo.outputDir, { force: true, recursive: true });
  const args = ["-D", `ruby_output=${demo.outputDir}`, "-D", "reflaxe_runtime"];
  for (const define of demo.defines) args.push("-D", define);
  args.push(
    "-cp", join(root, "src"),
    "-cp", demo.classPath,
    "-cp", join(root, "vendor", "reflaxe", "src"),
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    ...demo.entry,
  );

  console.log(`[hello] Compiling ${demo.label}`);
  console.log("[hello] A direct compile takes about 3 to 10 seconds, by machine and load. See docs/getting-started.md, \"What To Expect\".");
  const started = Date.now();
  const result = spawnSync(haxeCommand(), args, { cwd: root, encoding: "utf8", shell: process.platform === "win32" });
  if (result.error) {
    fail([
      `Could not start Haxe: ${result.error.message}`,
      "Run `npm install` in the repository root. It installs Haxe 4.3.7 into node_modules.",
    ]);
  }
  if (result.status !== 0) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    fail([
      "The compile failed. The first line above with a file name and a line number is the error to correct.",
      "docs/agent-workflow.md explains how to read a compile error.",
    ]);
  }
  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  const shown = join(demo.outputDir, demo.show);
  if (!existsSync(shown)) fail([`The compile did not write ${relative(root, shown)}.`]);
  console.log(`[hello] Compiled in ${seconds} s. Files written: ${countFiles(demo.outputDir)}, in ${relative(root, demo.outputDir)}`);
  return shown;
}

function printFile(path) {
  console.log("");
  console.log(`--- ${relative(root, path)} ---`);
  process.stdout.write(readFileSync(path, "utf8").replace(/\n?$/, "\n"));
  console.log("--- end ---");
}

function runRuby(path) {
  const result = spawnSync("ruby", [path], { cwd: root, encoding: "utf8" });
  if (result.error) {
    fail([
      "Ruby was not found on PATH, so the generated program did not run.",
      "Install Ruby 3.3 or newer, then run `npm run hello` again.",
    ]);
  }
  console.log("");
  console.log(`--- output of: ruby ${relative(root, path)} ---`);
  process.stdout.write(result.stdout ?? "");
  process.stderr.write(result.stderr ?? "");
  console.log("--- end ---");
  if (result.status !== 0) fail([`ruby stopped with status ${result.status}.`]);
}

const unknown = process.argv.slice(2).filter((argument) => argument !== "--rails");
if (unknown.length > 0) {
  fail([`Unknown argument: ${unknown.join(" ")}`, "Usage: node scripts/hello.js [--rails]"]);
}

if (process.argv.includes("--rails")) {
  printFile(compile(demos.rails));
  console.log("");
  console.log("[hello] Rails runs this file like a controller that you wrote by hand.");
  console.log("[hello] Next: in examples/todoapp_rails/src/controllers/TodosController.hx, change `Todo.f.title` to");
  console.log("[hello] `Todo.f.titel`. Run `npm run hello:rails` again and read the compile error.");
  console.log("[hello] To run the app: `rake todoapp:start` (needs Bundler and SQLite).");
} else {
  const mainRuby = compile(demos.ruby);
  printFile(mainRuby);
  runRuby(mainRuby);
  console.log("");
  console.log("[hello] Next: in examples/hello_world/Main.hx, change `puts` to `putz` in `main`.");
  console.log("[hello] Run `npm run hello` again and read the compile error.");
  console.log("[hello] For a Rails controller: `npm run hello:rails`.");
}

#!/usr/bin/env node

const { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { tmpdir } = require("node:os");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { sourceMapProblems } = require("./lib/source-map-evidence");

const root = resolve(__dirname, "..", "..");
const generatedDir = join(root, "examples", "todoapp_rails", "tmp", "e2e", "generated");
const wrapper = join(generatedDir, "haxe_todoapp.spec.js");
const entry = join(generatedDir, "haxe_todoapp", "spec.js");
const implementation = join(generatedDir, "haxe_todoapp", "e2e_haxe", "TodoappBrowserSpec.js");
const packageMarker = join(generatedDir, "package.json");

rmSync(generatedDir, { recursive: true, force: true });
run("haxe", ["examples/todoapp_rails/build-e2e.hxml"]);
writeFileSync(packageMarker, JSON.stringify({ type: "module" }, null, 2) + "\n");
writeFileSync(wrapper, 'import "./haxe_todoapp/spec.js";\n');

if (!existsSync(wrapper)) {
  fail(`missing generated Playwright wrapper ${relative(wrapper)}`);
}
if (!existsSync(entry)) {
  fail(`missing generated Playwright entry ${relative(entry)}`);
}
if (!existsSync(implementation)) {
  fail(`missing generated Playwright implementation ${relative(implementation)}`);
}

const wrapperJs = readFileSync(wrapper, "utf8");
const entryJs = readFileSync(entry, "utf8");
const implementationJs = readFileSync(implementation, "utf8");

assertIncludes(wrapperJs, 'import "./haxe_todoapp/spec.js"', wrapper);

for (const expected of [
  "TodoappBrowserSpec.main()",
  "import {TodoappBrowserSpec}",
]) {
  assertIncludes(entryJs, expected, entry);
}

for (const expected of [
  'import * as PlaywrightApi from "@playwright/test"',
  "PW.testPage(\"haxe-authored browser spec reuses typed RailsHx hooks\"",
  "async function (page)",
  "page.locator(\".\" + \"todo-shell\")",
  "page.locator(\"#\" + \"railshx-chat-list\")",
  'page.locator(".chat-panel turbo-cable-stream-source[connected]")',
  "page.locator(\"[\" + \"data-railshx-flash\" + \"]\")",
]) {
  assertIncludes(implementationJs, expected, implementation);
}

// build-e2e.hxml asks Genes for maps; check the emitted file, not the define.
const sourceMapFailures = sourceMapProblems(implementation, { haxeSource: "src/e2e_haxe/TodoappBrowserSpec.hx" });
if (sourceMapFailures.length > 0) {
  fail(`the Haxe spec has no usable source map:\n  ${sourceMapFailures.join("\n  ")}`);
}

checkLocatorOptions();

console.log("[haxe-playwright] OK");

// 1.x accepted every option. That code still compiles, and strict types reject a wrong name or type.
function checkLocatorOptions() {
  const probe = mkdtempSync(join(tmpdir(), "haxe-playwright-options-"));
  try {
    writeFileSync(join(probe, "Options.hx"), [
      "import rails.test.playwright.Types;",
      "class Options {",
      "\tstatic function main() {}",
      "\tstatic function use(page:Page) {",
      "\t\tvar saved = {timeout: 5};",
      "\t\tpage.getByText(\"a\", {exact: true}).click(saved);",
      "\t\tpage.locator(\"a\").click({timeout: 5, position: {x: 1, y: 2}, modifiers: [\"Alt\"]});",
      "\t\tpage.locator(\"a\").click({newer: true});",
      "\t\tpage.locator(\"a\").click({timeout: \"5\"});",
      "\t\tpage.getByLabel(\"a\", {exct: true});",
      "\t}",
      "}",
    ].join("\n"));
    const compile = (defines) => spawnSync("haxe", ["-cp", "std", "-cp", probe, "-main", "Options", "-js", join(probe, "out.js"), ...defines], { cwd: root, encoding: "utf8" });
    const open = compile([]);
    if (open.status !== 0) {
      fail(`Playwright options of 1.x no longer compile:\n${open.stderr}`);
    }
    const strict = compile(["-D", "reflaxe_ruby_strict_types"]);
    const lines = [...new Set([...strict.stderr.matchAll(/Options\.hx:(\d+):/g)].map((match) => match[1]))].join(",");
    if (strict.status === 0 || lines !== "8,9,10") {
      fail(`strict types must reject the options on lines 8, 9 and 10, not "${lines}":\n${strict.stderr}`);
    }
  } finally {
    rmSync(probe, { recursive: true, force: true });
  }
}

function run(command, args) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
    process.exit(result.status ?? 1);
  }
}

function assertIncludes(source, needle, file) {
  if (!source.includes(needle)) {
    fail(`${relative(file)} is missing ${needle}`);
  }
}

function relative(path) {
  return path.slice(root.length + 1);
}

function fail(message) {
  console.error(`[haxe-playwright] ERROR: ${message}`);
  process.exit(1);
}

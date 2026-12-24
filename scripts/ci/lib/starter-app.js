"use strict";

// The new app that `scripts/rails/app.rb` writes, and its server build.

const { readFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded, vendoredReflaxeSrc } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");
const compilerArgs = Object.freeze([
  ...["-cp", join(root, "src"), "-cp", vendoredReflaxeSrc],
  ...["--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()"],
]);

function createStarterApp(directory) {
  const created = spawnSyncBounded("ruby", ["-I", "lib", "scripts/rails/app.rb", "--output", directory], { cwd: root, encoding: "utf8" });
  if (created.status !== 0) throw new Error(`Unable to create the starter app.\n${created.stdout}${created.stderr}`);
}

// The build file of the app. The app has no installed package in a test, so the
// compiler comes from this checkout.
function starterServerArgs(directory) {
  return [
    ...compilerArgs,
    ...readFileSync(join(directory, "build.hxml"), "utf8")
      .split("\n")
      .filter((line) => line !== "" && !line.startsWith("#") && !/^(-lib reflaxe\.ruby$|--macro (reflaxe\.ruby\.Compiler|include))/.test(line))
      .flatMap((line) => [line.slice(0, line.indexOf(" ")), line.slice(line.indexOf(" ") + 1)]),
  ];
}

module.exports = { compilerArgs, createStarterApp, starterServerArgs };

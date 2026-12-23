#!/usr/bin/env node

const { existsSync, readdirSync, readFileSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for strict boundary tests.");
  process.exit(1);
}

expectFailure({
  name: "strict examples",
  fixture: "strict_examples",
  define: "reflaxe_ruby_strict_examples",
  expected: "BoundaryEnforcer: __ruby__ is not allowed in strict examples",
});

expectFailure({
  name: "strict mode",
  fixture: "strict_mode",
  define: "reflaxe_ruby_strict",
  expected: "StrictModeEnforcer: __ruby__ is not allowed in strict mode",
});

checkTypingWarnings();
checkBuildMacroErrors();

/**
 * After a `Context.error` in a build macro, Haxe adds "Build failure" at the
 * metadata of the framework. `UserCode.fail` prints only the real message.
 */
function checkBuildMacroErrors() {
  const macros = [
    ...["ChannelMacro", "ConnectionMacro", "HotwireContractMacro", "JobMacro", "ModelEnumMacro", "ModelMacro"].map((name) => join("std", "rails", "macros", `${name}.hx`)),
    join("std", "devisehx", "macros", "DeviseModelMacro.hx"),
    join("src", "reflaxe", "ruby", "macros", "RailsAttributeName.hx"),
    join("src", "reflaxe", "ruby", "macros", "RailsInlineMarkup.hx"),
    join("src", "reflaxe", "ruby", "macros", "RubyExtensionMacro.hx"),
  ];
  const problems = macros.filter((path) => /\bContext\s*\.\s*error\b/.test(readFileSync(join(root, path), "utf8")));
  if (problems.length > 0) {
    console.error(`Use reflaxe.macros.UserCode.fail in a build macro, not Context.error:\n  ${problems.join("\n  ")}`);
    process.exit(1);
  }
}

/**
 * Macros that run while Haxe types a module must warn with
 * `reflaxe.macros.TypingWarnings.warn`. A compile server does not type an
 * unchanged module again, so a direct `Context.warning` disappears from the
 * next rebuild although the fault is still there.
 *
 * All of `std/` and `src/` can run during typing, except the two directories of
 * the generator, which runs in full on every compile. The macros must not use a
 * generator file that warns.
 */
function checkTypingWarnings() {
  const helper = join("std", "reflaxe", "macros", "TypingWarnings.hx");
  const generator = [join("src", "reflaxe", "ruby", "compiler"), join("src", "reflaxe", "ruby", "rails")];
  const direct = /\bContext\s*\.\s*warning\b|\bimport\s+haxe\.macro\.Context\s*(?:\.|as\b|in\b)/;
  if (!direct.test("Context.warning(text, pos)") || !direct.test("import haxe.macro.Context.warning;") || direct.test("import haxe.macro.Context;")) {
    throw new Error("The pattern of the typing warning check is wrong.");
  }
  const sources = ["std", "src"].flatMap((dir) => haxeFiles(join(root, dir))).map((path) => ({
    path: relative(root, path),
    code: readFileSync(path, "utf8").replace(/\/\*[\s\S]*?\*\/|^\s*\/\/.*$/gm, ""),
  }));
  const isGenerator = ({ path }) => generator.some((dir) => path.startsWith(`${dir}/`));
  const warning = sources.filter(({ path, code }) => path !== helper && direct.test(code));
  const problems = warning.filter((source) => !isGenerator(source)).map(({ path }) => `${path} calls Context.warning`);
  // A generator file is found by the end of its path: `rails.RailsLoadCycles`.
  const names = warning.filter(isGenerator).map(({ path }) => path.replace(/\.hx$/, "").split("/").slice(-2).join("."));
  const macros = [join("std"), join("src", "reflaxe", "ruby", "macros"), join("src", "reflaxe", "ruby", "naming")];
  for (const { path, code } of sources) {
    if (!macros.some((dir) => path.startsWith(`${dir}/`))) continue;
    for (const name of names) {
      if (new RegExp(`\\bruby\\.${name.replace(".", "\\.")}\\b`).test(code)) problems.push(`${path} uses ${name}, which calls Context.warning`);
    }
  }
  if (names.length === 0 || problems.length > 0) {
    console.error(`Use reflaxe.macros.TypingWarnings.warn in code that runs while Haxe types a module:\n  ${problems.join("\n  ")}`);
    process.exit(1);
  }
}

function haxeFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) return haxeFiles(path);
    return entry.name.endsWith(".hx") ? [path] : [];
  });
}

function expectFailure({ name, fixture, define, expected }) {
  const result = run("haxe", [
    "-D",
    `ruby_output=${join(root, "test", ".generated", "strict_boundaries", fixture)}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    define,
    "-cp",
    join(root, "src"),
    "-cp",
    join(root, "test", "fixtures", "strict_boundaries", fixture),
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ]);

  if (result.status === 0) {
    console.error(`Expected ${name} compile to fail.`);
    process.exit(1);
  }

  const output = `${result.stdout}\n${result.stderr}`;
  if (!output.includes(expected)) {
    console.error(`${name} failure did not include expected diagnostic: ${expected}`);
    console.error(output);
    process.exit(1);
  }
}

function run(command, args) {
  return spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
}

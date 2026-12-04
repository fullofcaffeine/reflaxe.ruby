#!/usr/bin/env node

// Owner of examples/null_safety.
//
// Why a smoke and not only the snapshot: the example's claim is a compile
// error, and a snapshot cannot show an error. This script checks
// - stdout on the Haxe interpreter and on generated Ruby under both profiles;
// - that the `Try it:` edit named in the example fails the Reflaxe compile
//   with the null-safety diagnostic, so `@:nullSafety(Strict)` is known to be
//   active through the Ruby compiler and not only on the interpreter.

const { mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { checkTourOracles, compile, fail } = require("./lib/tour-example");

const root = resolve(__dirname, "..", "..");

checkTourOracles("null_safety");

const source = readFileSync(join(root, "examples", "null_safety", "Main.hx"), "utf8");
const anchor = "var name = find(2);\n";
if (source.split(anchor).length !== 2) {
  fail("examples/null_safety/Main.hx no longer has exactly one `var name = find(2);` line; update the Try-it check.");
}
const unsafeDir = join(root, "test", ".generated", "null_safety_try_it");
rmSync(unsafeDir, { force: true, recursive: true });
mkdirSync(join(unsafeDir, "src"), { recursive: true });
writeFileSync(join(unsafeDir, "src", "Main.hx"), source.replace(anchor, `${anchor}\t\tSys.println(name.length);\n`));

const unsafe = compile(join(unsafeDir, "src"), join(unsafeDir, "out"));
const diagnostic = 'Null safety: Cannot access "length" of a nullable value.';
if (unsafe.status === 0 || !`${unsafe.stdout}\n${unsafe.stderr}`.includes(diagnostic)) {
  fail(`null_safety Try-it edit must fail the compile with: ${diagnostic}`, unsafe);
}

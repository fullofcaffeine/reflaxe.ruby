#!/usr/bin/env node

"use strict";

/**
 * Opt-in output namespace of pure Ruby output:
 * `-D reflaxe_ruby_namespace_root=<Module>` and
 * `-D reflaxe_ruby_prune_type_shells`.
 *
 * Why: default output declares the Haxe std types, the package modules and
 * the hxruby runtime at Ruby's top level (`::Std`, `::Type`, `::Haxe`,
 * `::Ruby`, `::HXRuby`). A library that a host application requires must not
 * do that. The defines nest everything below one module and drop the empty
 * type shells that the program does not name. Both must leave behavior
 * unchanged, and the default output must stay as it is.
 *
 * What it proves, with the Haxe interpreter as the oracle for one program
 * that uses type tokens, reflection by name, enums, exceptions, maps, Xml and
 * static initializers that need the loader:
 * - the program prints the same text in four builds: default, root only,
 *   pruning only, and both;
 * - loading a rooted output adds exactly one top-level constant, and Ruby
 *   prints no warning under `-w` (the default output warns that `::Ruby` is
 *   reserved);
 * - handwritten Ruby reaches the generated classes below the root;
 * - two outputs with different roots load into one process without sharing
 *   or redefining a runtime, also when one runtime has other text (another
 *   compiler version), and a default output loads beside a rooted one;
 * - a rooted loader leaves `$LOAD_PATH` alone, so a generated `std.rb` does
 *   not answer the host's `require "std"`;
 * - two outputs with the same root share one namespace: a runtime with other
 *   text prints the load check warning of hxruby/core.rb once, which shows
 *   that the check sits outside the root and looks below it;
 * - pruning keeps the shell of an abstract that the program names
 *   (`Std.isOfType(value, Int)`) and writes neither an unused shell nor an
 *   abstract implementation class without members; the default writes all;
 * - an invalid root, a root that would reopen a Ruby constant, and the
 *   define in Rails mode stop the compile.
 *
 * The generated shape is pinned by the snapshot cases
 * hello_world_namespace_root and rubyhx_cli_namespace_root. The differential
 * lane runs every fixture with the defines through
 * `npm run test:differential -- -D reflaxe_ruby_namespace_root=Hx -D reflaxe_ruby_prune_type_shells`.
 */

const { appendFileSync, cpSync, existsSync, mkdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const generatedRoot = join(root, "test", ".generated", "ruby_namespace_root");
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
const rootDefine = "reflaxe_ruby_namespace_root";
const pruneDefine = "reflaxe_ruby_prune_type_shells";
let failures = 0;

if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for the namespace root smoke.");
  process.exit(1);
}

rmSync(generatedRoot, { force: true, recursive: true });
mkdirSync(generatedRoot, { recursive: true });

const programFiles = {
  "app/Shape.hx": "package app;\nenum Shape {\n  Circle(radius:Int);\n  Square;\n}\n",
  "app/Base.hx": "package app;\nclass Base {\n  public function new() {}\n  public function name():String {\n    return \"base\";\n  }\n}\n",
  // CycA and CycB use each other, so the loader calls their initializers
  // (the program of scripts/ci/ruby-loader-smoke.js).
  "app/Journal.hx": "package app;\nclass Journal {\n  public static var lines:Array<String> = [];\n  public static function note(label:String, value:Int):Int {\n    lines.push(label);\n    return value;\n  }\n}\n",
  "app/CycA.hx": "package app;\nclass CycA {\n  public static var x:Int = Journal.note(\"CycA.x\", CycB.y + 1);\n  public static var k:Int = 5;\n}\n",
  "app/CycB.hx": "package app;\nclass CycB {\n  public static var y:Int = Journal.note(\"CycB.y saw \" + Std.string(CycA.k), 2);\n}\n",
  "app/Report.hx": "package app;\nclass Report extends Base {\n  public static var count:Int = 21;\n  override public function name():String {\n    return \"report\";\n  }\n}\n",
  // Meters has a method, so its implementation class has a member. Tag has none.
  "app/Meters.hx": "package app;\nabstract Meters(Int) {\n  public function new(value:Int) {\n    this = value;\n  }\n  public function twice():Int {\n    return this * 2;\n  }\n}\n",
  "app/Tag.hx": "package app;\nabstract Tag(String) from String to String {}\n",
  "Main.hx": [
    "import app.Report;",
    "import app.Shape;",
    "class Main {",
    "  static function main():Void {",
    "    var values:Array<Dynamic> = [1, 1.5, \"text\", true, new Report(), Shape.Circle(2)];",
    "    for (value in values) {",
    "      Sys.println([Std.isOfType(value, Int), Std.isOfType(value, Float), Std.isOfType(value, String), Std.isOfType(value, Bool), Std.isOfType(value, app.Base), Std.isOfType(value, Shape)].join(\" \"));",
    "    }",
    "    Sys.println(Type.getClassName(Type.getClass(new Report())));",
    "    Sys.println(Type.getClassName(Type.getSuperClass(Report)));",
    "    Sys.println(Type.resolveClass(\"app.Report\") == Report);",
    "    Sys.println(Type.resolveClass(\"app.Missing\") == null);",
    "    Sys.println(Type.resolveClass(\"String\") == String);",
    "    Sys.println(Type.resolveEnum(\"app.Shape\") == Shape);",
    "    Sys.println(Type.getEnumName(Type.getEnum(Shape.Square)));",
    "    Sys.println(Type.createEnum(Shape, \"Circle\", [5]));",
    "    var made:app.Base = Type.createInstance(Type.resolveClass(\"app.Report\"), []);",
    "    Sys.println(made.name());",
    "    switch (Type.typeof(made)) {",
    "      case TClass(type): Sys.println(\"class \" + Type.getClassName(type));",
    "      default: Sys.println(\"other\");",
    "    }",
    "    switch (Type.typeof(Shape.Square)) {",
    "      case TEnum(type): Sys.println(\"enum \" + Type.getEnumName(type));",
    "      default: Sys.println(\"other\");",
    "    }",
    "    Sys.println(Type.typeof(1) == TInt);",
    "    Sys.println(Std.downcast(made, Report) != null);",
    "    try {",
    "      throw \"text thrown\";",
    "    } catch (error:String) {",
    "      Sys.println(error);",
    "    }",
    "    try {",
    "      throw new haxe.Exception(\"exception thrown\");",
    "    } catch (error:haxe.Exception) {",
    "      Sys.println(error.message);",
    "    }",
    // The runtime raises this one itself, by its top-level name in core.rb.
    "    var items:Array<Int> = [];",
    "    var index = -1;",
    "    try {",
    "      items[index] = 1;",
    "    } catch (error:haxe.Exception) {",
    "      Sys.println(error.message);",
    "    }",
    "    var counts = new Map<String, Int>();",
    "    counts.set(\"a\", 1);",
    "    Sys.println(counts);",
    "    Sys.println(Xml.parse(\"<list><item/></list>\").firstElement().nodeName);",
    "    Sys.println(Math.max(Report.count, 2) + \" x=\" + app.CycA.x + \" k=\" + app.CycA.k + \" y=\" + app.CycB.y + \" journal=\" + app.Journal.lines.join(\",\"));",
    "    var tag:app.Tag = \"tagged\";",
    "    Sys.println(new app.Meters(4).twice() + \" \" + tag);",
    "  }",
    "}",
    "",
  ].join("\n"),
};

function writeSources(name, files) {
  const sourceRoot = join(generatedRoot, name, "src");
  for (const [relativePath, source] of Object.entries(files)) {
    const path = join(sourceRoot, relativePath);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, source);
  }
  return sourceRoot;
}

function compile(name, sourceRoot, defines, entry = ["-main", "Main"]) {
  return spawnSync("haxe", [
    "-D", `ruby_output=${join(generatedRoot, name, "out")}`,
    "-D", "reflaxe_runtime",
    ...defines.flatMap((define) => ["-D", define]),
    "-cp", join(root, "src"),
    "-cp", sourceRoot,
    "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    ...entry,
  ], { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

function fail(label, message, result) {
  if (result) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
  }
  console.error(`[ruby-namespace-root] ${label}: ${message}`);
  failures += 1;
}

// Runs Ruby with warnings on. `known` is the one warning of default output.
function expectRuby(label, args, expected, known = null) {
  const result = spawnSync("ruby", ["-w", ...args], { cwd: root, encoding: "utf8" });
  const warnings = result.stderr.split("\n").filter((line) => line !== "" && !(known && known.test(line)));
  if (result.status !== 0) {
    fail(label, "Ruby failed.", result);
  } else if (result.stdout !== expected) {
    fail(label, `expected ${JSON.stringify(expected)}, got ${JSON.stringify(result.stdout)}.`);
  } else if (warnings.length > 0) {
    fail(label, `Ruby printed a warning:\n${warnings.join("\n")}`);
  }
}

function expectFiles(label, out, present, absent) {
  for (const file of present) {
    if (!existsSync(join(out, file))) fail(label, `expected the file ${file}.`);
  }
  for (const file of absent) {
    if (existsSync(join(out, file))) fail(label, `the file ${file} must not be written.`);
  }
}

// 1. One program, four builds, one oracle.
const sourceRoot = writeSources("program", programFiles);
const oracle = spawnSync("haxe", ["-cp", sourceRoot, "-main", "Main", "--interp"], { cwd: root, encoding: "utf8" });
if (oracle.status !== 0) {
  fail("oracle", "the Haxe interpreter did not run the program.", oracle);
}
const builds = [
  { name: "default", defines: [] },
  { name: "root", defines: [`${rootDefine}=Hx`] },
  { name: "prune", defines: [pruneDefine] },
  { name: "root_and_prune", defines: [`${rootDefine}=Acme::Reports`, pruneDefine] },
];
// `Int` is named by Std.isOfType. `Void`, `Any`, `haxe.ds.Map` and the two
// abstracts of the program are never values. `Any` has no method that is
// not inline, so its implementation class has no members; `Meters` has one.
const usedShell = "int.rb";
const unusedShells = ["void.rb", "any.rb", "haxe/ds/map.rb", "app/meters.rb", "app/tag.rb"];
const memberlessImplementations = ["any/any_impl.rb", "haxe/ds/map/map_impl.rb"];
const implementationWithMembers = "app/meters/meters_impl.rb";
for (const build of builds) {
  const result = compile(build.name, sourceRoot, build.defines);
  build.out = join(generatedRoot, build.name, "out");
  build.ok = result.status === 0;
  if (!build.ok) {
    fail(build.name, "expected the compile to pass.", result);
    continue;
  }
  const rooted = build.defines.some((define) => define.startsWith(rootDefine));
  expectRuby(`${build.name}: ruby run.rb`, [join(build.out, "run.rb")], oracle.stdout, rooted ? null : /::Ruby is reserved/);
  if (build.defines.includes(pruneDefine)) {
    expectFiles(build.name, build.out, [usedShell, implementationWithMembers], [...unusedShells, ...memberlessImplementations]);
  } else {
    expectFiles(build.name, build.out, [usedShell, implementationWithMembers, ...unusedShells, ...memberlessImplementations], []);
  }
}

// 2. A rooted output defines one top-level constant, and Ruby code uses the
// generated classes below it. The Ruby libraries that the output requires
// (`uri`, `cgi`) define their own constants; only a constant that a file of
// the output defines counts.
const added = (loader) => `before = Object.constants; require ${JSON.stringify(loader)}; out = File.dirname(${JSON.stringify(loader)}); puts (Object.constants - before).select { |name| Object.const_source_location(name).first.to_s.start_with?(out) }.sort.join(",")`;
if (builds[1].ok) {
  const loader = join(builds[1].out, "hx_loader");
  expectRuby("root: top-level constants", ["-e", added(loader)], "Hx\n");
  expectRuby("root: Ruby caller", ["-e", `require ${JSON.stringify(loader)}; puts Hx::App::Report.new.name; puts Hx::App::Report.__hx_name; puts Hx::HXRuby.type_resolve_class("app.Report") == Hx::App::Report; puts defined?(::HXRuby).inspect`], "report\napp.Report\ntrue\nnil\n");
}
if (builds[3].ok) {
  expectRuby("nested root: top-level constants", ["-e", added(join(builds[3].out, "hx_loader"))], "Acme\n");
}

// 3. Two rooted outputs in one process: no shared runtime, no redefinition.
if (builds[1].ok && builds[3].ok) {
  const first = join(builds[1].out, "hx_loader");
  const second = join(builds[3].out, "hx_loader");
  const report = "puts Hx::App::Report.count + Acme::Reports::App::Report.count; puts Hx::HXRuby.equal?(Acme::Reports::HXRuby); puts Hx::App::Report.equal?(Acme::Reports::App::Report)";
  expectRuby("two roots", ["-e", `require ${JSON.stringify(first)}; require ${JSON.stringify(second)}; ${report}`], "42\nfalse\nfalse\n");
  expectRuby("two roots, other order", ["-e", `require ${JSON.stringify(second)}; require ${JSON.stringify(first)}; ${report}`], "42\nfalse\nfalse\n");
}

// 4. Shared process state beyond constants. A rooted loader does not touch
// `$LOAD_PATH` (the default loader puts its directory first), so a host file
// on the load path keeps its feature name.
if (builds[1].ok) {
  const loader = join(builds[1].out, "hx_loader");
  const host = join(generatedRoot, "host");
  mkdirSync(host, { recursive: true });
  writeFileSync(join(host, "std.rb"), "HOST_STD = \"host std.rb\"\n");
  expectRuby("root: load path", ["-I", host, "-e", `before = $LOAD_PATH.dup; require ${JSON.stringify(loader)}; puts ($LOAD_PATH - before).grep(/ruby_namespace_root/).inspect; require "std"; puts HOST_STD`], "[]\nhost std.rb\n");
}

// 5. Outputs of different compiler versions: copy a build and give its
// runtime other text. With different roots nothing is shared, so Ruby prints
// no warning. With the same root the load check of core.rb warns once.
function changedCopy(build, name) {
  const out = join(generatedRoot, name, "out");
  rmSync(dirname(out), { force: true, recursive: true });
  cpSync(build.out, out, { recursive: true });
  for (const file of ["core.rb", "hx_exception.rb"]) {
    appendFileSync(join(out, "hxruby", file), "# Written by another compiler version.\n");
  }
  return out;
}
if (builds[1].ok && builds[3].ok) {
  const first = join(builds[1].out, "hx_loader");
  const changed = changedCopy(builds[3], "root_and_prune_changed");
  const report = "puts Hx::App::Report.count + Acme::Reports::App::Report.count; puts Hx::HXRuby.equal?(Acme::Reports::HXRuby); puts Hx::App::Report.equal?(Acme::Reports::App::Report)";
  expectRuby("two roots, two runtime versions", ["-e", `require ${JSON.stringify(first)}; require ${JSON.stringify(join(changed, "hx_loader"))}; ${report}`], "42\nfalse\nfalse\n");
}
if (builds[0].ok && builds[1].ok) {
  // A library with a root inside a program that has none.
  const both = `require ${JSON.stringify(join(builds[0].out, "hx_loader"))}; require ${JSON.stringify(join(builds[1].out, "hx_loader"))}; puts Hx::App::Report.count; puts HXRuby.equal?(Hx::HXRuby)`;
  expectRuby("default output and a root", ["-e", both], "21\nfalse\n", /::Ruby is reserved/);
  const changed = changedCopy(builds[1], "root_changed");
  const coreFiles = [join(builds[1].out, "hxruby", "core.rb"), join(changed, "hxruby", "core.rb")];
  const result = spawnSync("ruby", ["-e", `require ${JSON.stringify(join(builds[1].out, "hx_loader"))}; require ${JSON.stringify(join(changed, "hx_loader"))}; puts Hx::HXRuby.method(:stringify).source_location.first`], { cwd: root, encoding: "utf8" });
  const warnings = result.stderr.split("hxruby: this process loads two different hxruby runtimes:").length - 1;
  if (result.status !== 0) {
    fail("same root, two runtime versions", "Ruby failed.", result);
  } else if (result.stdout !== `${coreFiles[1]}\n`) {
    fail("same root, two runtime versions", `the second runtime must replace the first; got ${JSON.stringify(result.stdout)}.`);
  } else if (warnings !== 1 || !coreFiles.every((file) => result.stderr.includes(`  ${file}\n`))) {
    fail("same root, two runtime versions", `expected one warning that names both files, got:\n${result.stderr}`);
  }
}

// 6. Bad values stop the compile.
const negativeCases = [
  { name: "lower_case_root", defines: [`${rootDefine}=mylib`], expected: ["Invalid `-D reflaxe_ruby_namespace_root` value \"mylib\"", "MyCompany::MyLib"] },
  { name: "empty_segment_root", defines: [`${rootDefine}=My::`], expected: ["Invalid `-D reflaxe_ruby_namespace_root` value \"My::\""] },
  { name: "ruby_constant_root", defines: [`${rootDefine}=Kernel`], expected: ["would reopen Ruby's own `Kernel`"] },
  { name: "runtime_constant_root", defines: [`${rootDefine}=HXRuby`], expected: ["would reopen Ruby's own `HXRuby`"] },
  { name: "rails_mode_root", defines: [`${rootDefine}=Hx`, "reflaxe_ruby_rails"], expected: ["applies to pure Ruby output only"] },
];
for (const testCase of negativeCases) {
  const result = compile(testCase.name, sourceRoot, testCase.defines);
  const output = `${result.stdout}${result.stderr}`;
  if (result.status === 0) {
    fail(testCase.name, "expected the compile to fail.");
    continue;
  }
  for (const expected of testCase.expected) {
    if (!output.includes(expected)) fail(testCase.name, `diagnostic lacks ${JSON.stringify(expected)}. Got:\n${output}`);
  }
}

if (failures > 0) {
  console.error(`[ruby-namespace-root] FAIL: ${failures} problem(s)`);
  process.exit(1);
}
console.log(`[ruby-namespace-root] OK: ${builds.length} builds print what Haxe prints, a rooted output adds one top-level constant, two roots share nothing, pruning writes only named shells, and ${negativeCases.length} bad values fail closed`);

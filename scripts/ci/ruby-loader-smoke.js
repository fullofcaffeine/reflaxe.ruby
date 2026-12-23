#!/usr/bin/env node

"use strict";

/**
 * Entry-file contract of pure Ruby output: hx_loader.rb, run.rb, main.rb.
 *
 * Why: static initialization order (RubyStaticInitOrder) is kept by the file
 * that loads the output. That file was run.rb, which exists only with -main.
 * A library build had no such file, `ruby main.rb` called Main.main without
 * loading the other classes, and a class file with deferred initializers
 * that was required on its own kept nil static variables.
 *
 * What it proves, with one program whose classes CycA and CycB need each
 * other while they load, and with the Haxe interpreter as the oracle:
 * - a library build (no -main) writes hx_loader.rb and no run.rb, and
 *   `require "<out>/hx_loader"` gives the values that Haxe gives;
 * - requiring one class file with deferred initializers gives the same
 *   values, because that file loads the loader;
 * - `ruby run.rb`, `ruby main.rb` (relative and absolute path), and
 *   `require "main"` after the loader each run the static initializers
 *   once and print what Haxe prints;
 * - Ruby prints no warning for any of these under `-w`;
 * - two separately compiled outputs with a cycle each load into one Ruby
 *   process in both orders, through the loaders or through one class file;
 * - their two copies of hxruby/core.rb have the same text, so the second
 *   stops at its load check: Ruby defines no runtime method twice, and the
 *   runtime in use is the first copy; the same holds for the hxruby gem and
 *   an output, and for two copies of hxruby/hx_exception.rb;
 * - a copy with other text (as another compiler version writes it) prints
 *   one warning that names both files and the namespace root define, and
 *   then replaces the runtime in use, as before;
 * - a Main with deferred initializers still runs through run.rb and main.rb;
 * - a class file loads first when it extends a deferred class, has private
 *   types in nested files, or extends a private class of its own module;
 * - a Haxe type whose file would be hx_loader.rb, or run.rb in a build with
 *   Main.main, stops the compile;
 * - an output with a file named like a Ruby library file (net/http.rb) leaves
 *   `require "net/http"` to Ruby.
 *
 * The differential lane cannot express this: it always compiles with -main
 * and starts run.rb. The loader shape is pinned by the snapshot case
 * static_init_order.
 */

const { appendFileSync, cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const generatedRoot = join(root, "test", ".generated", "ruby_loader");
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
let failures = 0;

if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for the loader smoke.");
  process.exit(1);
}

rmSync(generatedRoot, { force: true, recursive: true });
mkdirSync(generatedRoot, { recursive: true });

// CycA and CycB use each other, so their initializers are deferred. Journal
// counts every initializer that runs: a second run would show in `report`.
const libraryFiles = {
  "lib/Journal.hx": "package lib;\nclass Journal {\n  public static var lines:Array<String> = [];\n  public static function note(label:String, value:Int):Int {\n    lines.push(label);\n    return value;\n  }\n}\n",
  "lib/CycA.hx": "package lib;\nclass CycA {\n  public static var x:Int = Journal.note(\"CycA.x\", CycB.y + 1);\n  public static var k:Int = 5;\n}\n",
  "lib/CycB.hx": "package lib;\nclass CycB {\n  public static var y:Int = Journal.note(\"CycB.y saw \" + Std.string(CycA.k), 2);\n}\n",
  "lib/Report.hx": "package lib;\nclass Report {\n  public static var plain:Int = Journal.note(\"Report.plain\", 7);\n  public static function report():String {\n    return \"x=\" + CycA.x + \" k=\" + CycA.k + \" y=\" + CycB.y + \" plain=\" + plain + \" journal=\" + Journal.lines.join(\",\");\n  }\n}\n",
};
const libraryTypes = ["lib.Journal", "lib.CycA", "lib.CycB", "lib.Report"];
const programFiles = {
  ...libraryFiles,
  "Main.hx": "class Main {\n  static var started:Int = lib.Journal.note(\"Main.started\", 1);\n  static function main():Void {\n    Sys.println(lib.Report.report() + \" started=\" + started);\n  }\n}\n",
};
// The library has no Main, so its oracle is a program that prints the report.
const libraryOracleFiles = {
  ...libraryFiles,
  "Main.hx": "class Main {\n  static function main():Void {\n    Sys.println(lib.Report.report());\n  }\n}\n",
};
const printReport = "puts Lib::Report.report";

function writeSources(name, files) {
  const sourceRoot = join(generatedRoot, name, "src");
  for (const [relativePath, source] of Object.entries(files)) {
    const path = join(sourceRoot, relativePath);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, source);
  }
  return sourceRoot;
}

function compile(name, files, entry) {
  return compileSources(name, writeSources(name, files), entry);
}

function compileSources(name, sourceRoot, entry) {
  return spawnSync("haxe", [
    "-D", `ruby_output=${join(generatedRoot, name, "out")}`,
    "-D", "reflaxe_runtime",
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
  console.error(`[ruby-loader] ${label}: ${message}`);
  failures += 1;
}

function oracle(name, files) {
  return oracleSources(name, writeSources(name, files));
}

function oracleSources(name, sourceRoot) {
  const result = spawnSync("haxe", ["-cp", sourceRoot, "-main", "Main", "--interp"], { cwd: root, encoding: "utf8" });
  if (result.status !== 0) {
    fail(name, "the Haxe interpreter did not run the oracle program.", result);
    return null;
  }
  return result.stdout;
}

// Runs Ruby with warnings on. The output must equal `expected`, and Ruby must
// print no warning: a circular require is reported that way. One warning is
// known and not about loading: Ruby 3.5 reserves the constant `Ruby`, which
// the std package `ruby` still uses.
function expectRuby(label, args, expected, cwd = root, known = /::Ruby is reserved/) {
  const result = spawnSync("ruby", ["-w", ...args], { cwd, encoding: "utf8" });
  const warnings = result.stderr.split("\n").filter((line) => line !== "" && !known.test(line));
  if (result.status !== 0) {
    fail(label, "Ruby failed.", result);
  } else if (result.stdout !== expected) {
    fail(label, `expected ${JSON.stringify(expected)}, got ${JSON.stringify(result.stdout)}.`);
  } else if (warnings.length > 0) {
    fail(label, `Ruby printed a warning:\n${warnings.join("\n")}`);
  }
}

function expectText(label, path, expected, forbidden = []) {
  if (!existsSync(path)) {
    fail(label, `missing file ${path}.`);
    return;
  }
  const text = readFileSync(path, "utf8");
  for (const snippet of expected) {
    if (!text.includes(snippet)) fail(label, `${path} lacks ${JSON.stringify(snippet)}.`);
  }
  for (const snippet of forbidden) {
    if (text.includes(snippet)) fail(label, `${path} must not contain ${JSON.stringify(snippet)}.`);
  }
}

// 1. Library build: no -main, so no run.rb.
const libraryExpected = oracle("library_oracle", libraryOracleFiles);
const library = compile("library", libraryFiles, libraryTypes);
if (library.status !== 0) {
  fail("library", "expected the compile to pass.", library);
} else if (libraryExpected != null) {
  const out = join(generatedRoot, "library", "out");
  if (existsSync(join(out, "run.rb"))) fail("library", "a build without Main.main must not write run.rb.");
  expectText("library loader", join(out, "hx_loader.rb"), [
    "# Generated by reflaxe.ruby\n# Loads every generated file in the order in which Haxe initializes the classes.\n# Require this file to use the output as a library.\n$LOAD_PATH.unshift(__dir__)",
    'loading = caller_locations.select { |frame| frame.label == "<top (required)>" }.map(&:absolute_path)',
    'require_relative "lib/cyc_b" unless loading.include?(File.join(__dir__, "lib/cyc_b.rb"))',
    "Lib::CycB.__hx_static_init",
    "Lib::CycA.__hx_static_init",
  ], ["Main.main"]);
  expectText("library deferred class", join(out, "lib", "cyc_b.rb"), [
    "def self.__hx_static_init",
    'require_relative "../hx_loader" unless caller_locations.any? { |frame| frame.absolute_path == File.expand_path("../hx_loader.rb", __dir__) }',
  ], ["$"]);
  // A class without deferred initializers has no tie to the loader.
  expectText("library plain class", join(out, "lib", "journal.rb"), ["class Journal"], ["hx_loader"]);
  expectRuby("library via loader", ["-e", `require ${JSON.stringify(join(out, "hx_loader"))}; ${printReport}`], libraryExpected);
  // The loader is idempotent: a second require runs no initializer again.
  expectRuby("library loader twice", ["-e", `2.times { require ${JSON.stringify(join(out, "hx_loader"))} }; ${printReport}`], libraryExpected);
  for (const file of ["cyc_a", "cyc_b"]) {
    expectRuby(`library via lib/${file}.rb`, ["-e", `require ${JSON.stringify(join(out, "lib", file))}; ${printReport}`], libraryExpected);
  }
  expectRuby("library on the load path", ["-I", out, "-e", `require "lib/cyc_a"; require "hx_loader"; ${printReport}`], libraryExpected);
}

// 2. Program build: run.rb, main.rb as a script, and main.rb as a library file.
const programExpected = oracle("program_oracle", programFiles);
const program = compile("program", programFiles, ["-main", "Main"]);
if (program.status !== 0) {
  fail("program", "expected the compile to pass.", program);
} else if (programExpected != null) {
  const out = join(generatedRoot, "program", "out");
  expectText("program run.rb", join(out, "run.rb"), ['require_relative "hx_loader"\nMain.main\n'], ['require_relative "main"', "__hx_static_init"]);
  expectText("program loader", join(out, "hx_loader.rb"), ['require_relative "main"', "Lib::CycA.__hx_static_init"], ["Main.main"]);
  expectText("program main.rb", join(out, "main.rb"), ['if __FILE__ == $PROGRAM_NAME && caller.empty?\n  require_relative "run"\n  return\nend'], ["Main.main()"]);
  expectRuby("ruby run.rb", [join(out, "run.rb")], programExpected);
  expectRuby("ruby main.rb (absolute path)", [join(out, "main.rb")], programExpected);
  expectRuby("ruby main.rb (relative path)", ["main.rb"], programExpected, out);
  // Required as a library, main.rb does not start the program by itself.
  expectRuby("require main after the loader", ["-e", `require ${JSON.stringify(join(out, "hx_loader"))}; require ${JSON.stringify(join(out, "main"))}; Main.main`], programExpected);
  expectRuby("require run", ["-e", `require ${JSON.stringify(join(out, "run"))}`], programExpected);
}

// 3. Two outputs in one Ruby process. Each is compiled on its own and has a
// static cycle. A direct require of a deferred class file of one output must
// still start the loader of that output when the other output is already
// loaded, in both orders. The guards use file paths, not process-wide state.
const otherFiles = {
  "other/Left.hx": "package other;\nclass Left {\n  public static var x:Int = Right.y + 10;\n  public static var k:Int = 4;\n}\n",
  "other/Right.hx": "package other;\nclass Right {\n  public static var y:Int = 100;\n  public static var seen:String = Std.string(Left.k);\n  public static function report():String {\n    return \"x=\" + Left.x + \" k=\" + Left.k + \" y=\" + y + \" seen=\" + seen;\n  }\n}\n",
};
const otherExpected = oracle("other_oracle", {
  ...otherFiles,
  "Main.hx": "class Main {\n  static function main():Void {\n    Sys.println(other.Right.report());\n  }\n}\n",
});
const other = compile("other_library", otherFiles, ["other.Left", "other.Right"]);
if (other.status !== 0) {
  fail("other_library", "expected the compile to pass.", other);
} else if (library.status === 0 && libraryExpected != null && otherExpected != null) {
  const first = join(generatedRoot, "library", "out");
  const second = join(generatedRoot, "other_library", "out");
  const both = `${printReport}; puts Other::Right.report`;
  const expected = libraryExpected + otherExpected;
  // Both outputs declare the Haxe std classes at the top level, so the second
  // copy reopens the first and Ruby reports that under -w (default output;
  // -D reflaxe_ruby_namespace_root separates them, see
  // scripts/ci/ruby-namespace-root-smoke.js). The runtime is not among them:
  // its second copy has the same text and stops at its load check, so a
  // warning that names a file under hxruby/ fails this smoke.
  const sharedRuntime = /::Ruby is reserved|^(?!.*\/hxruby\/).*(method redefined|previous definition|already initialized constant)/;
  const entries = [
    ["loader and loader", join(first, "hx_loader"), join(second, "hx_loader")],
    ["loader and deferred file", join(first, "hx_loader"), join(second, "other", "right")],
    ["deferred file and loader", join(first, "lib", "cyc_b"), join(second, "hx_loader")],
    ["deferred file and deferred file", join(first, "lib", "cyc_a"), join(second, "other", "left")],
  ];
  for (const [label, firstEntry, secondEntry] of entries) {
    expectRuby(`two outputs: ${label}`, ["-e", `require ${JSON.stringify(firstEntry)}; require ${JSON.stringify(secondEntry)}; ${both}`], expected, root, sharedRuntime);
    expectRuby(`two outputs, other order: ${label}`, ["-e", `require ${JSON.stringify(secondEntry)}; require ${JSON.stringify(firstEntry)}; ${both}`], expected, root, sharedRuntime);
  }
  checkRuntimeCopies(first, second, both, expected, sharedRuntime);
}

// The load check at the top of hxruby/core.rb and hxruby/hx_exception.rb.
// `runtimeFile` prints the file that defined the runtime in use.
function checkRuntimeCopies(first, second, both, expected, sharedRuntime) {
  const firstCore = join(first, "hxruby", "core.rb");
  const secondCore = join(second, "hxruby", "core.rb");
  if (readFileSync(firstCore, "utf8") !== readFileSync(secondCore, "utf8")) {
    fail("runtime copies", "two outputs of one compiler must carry the same hxruby/core.rb.");
    return;
  }
  const runtimeFile = 'puts HXRuby.method(:stringify).source_location.first';
  const load = (...entries) => entries.map((entry) => `require ${JSON.stringify(entry)}`).join("; ");
  expectRuby("same runtime: the first copy stays", ["-e", `${load(join(first, "hx_loader"), join(second, "hx_loader"))}; ${both}; ${runtimeFile}`], `${expected}${firstCore}\n`, root, sharedRuntime);
  // The hxruby gem loads runtime/hxruby/core.rb and hx_exception.rb; an output
  // of the same compiler carries the same text. Neither has std classes, so
  // Ruby must print no warning at all.
  const gemCore = join(root, "runtime", "hxruby", "core.rb");
  expectRuby("the hxruby gem and an output", ["-I", join(root, "lib"), "-e", `require "hxruby"; ${load(join(second, "hx_loader"))}; puts Other::Right.report; ${runtimeFile}`], `${otherExpected}${gemCore}\n`);

  // Two copies of hx_exception.rb with the same text, and one with other text.
  const exceptionRoot = join(generatedRoot, "exception_copies");
  const exceptionFile = join(root, "runtime", "hxruby", "hx_exception.rb");
  const exceptionCopy = join(exceptionRoot, "same", "hx_exception.rb");
  const exceptionChanged = join(exceptionRoot, "changed", "hx_exception.rb");
  mkdirSync(dirname(exceptionCopy), { recursive: true });
  mkdirSync(dirname(exceptionChanged), { recursive: true });
  cpSync(exceptionFile, exceptionCopy);
  cpSync(exceptionFile, exceptionChanged);
  appendFileSync(exceptionChanged, "# Written by another compiler version.\n");
  const exceptionInUse = 'puts HxException.method(:caught).source_location.first; puts HxException.caught("thrown").unwrap';
  expectRuby("same exception class: the first copy stays", ["-e", `${load(exceptionFile, exceptionCopy)}; ${exceptionInUse}`], `${exceptionFile}\nthrown\n`);
  expectWarning("other exception class", ["-e", `${load(exceptionFile, exceptionChanged)}; ${exceptionInUse}`], `${exceptionChanged}\nthrown\n`, "two different hxruby exception classes", [exceptionFile, exceptionChanged]);

  // A runtime with other text, as another compiler version writes it: copy the
  // second output and change its core.rb.
  const changed = join(generatedRoot, "changed_runtime", "out");
  rmSync(dirname(changed), { force: true, recursive: true });
  cpSync(second, changed, { recursive: true });
  const changedCore = join(changed, "hxruby", "core.rb");
  appendFileSync(changedCore, "# Written by another compiler version.\n");
  const changedBoth = `${printReport}; puts Other::Right.report`;
  expectWarning("other runtime", ["-e", `${load(join(first, "hx_loader"), join(changed, "hx_loader"))}; ${changedBoth}; ${runtimeFile}`], `${expected}${changedCore}\n`, "two different hxruby runtimes", [firstCore, changedCore]);
}

// Runs Ruby without -w, as an application runs. The output must equal
// `expected`, and stderr must hold the load check warning exactly once, with
// each of `files` and the define that separates two outputs.
function expectWarning(label, args, expected, message, files) {
  const result = spawnSync("ruby", args, { cwd: root, encoding: "utf8" });
  const count = result.stderr.split(`hxruby: this process loads ${message}:`).length - 1;
  if (result.status !== 0) {
    fail(label, "Ruby failed.", result);
  } else if (result.stdout !== expected) {
    fail(label, `expected ${JSON.stringify(expected)}, got ${JSON.stringify(result.stdout)}.`);
  } else if (count !== 1) {
    fail(label, `expected one warning about ${message}, got ${count}:\n${result.stderr}`);
  } else {
    for (const snippet of [...files.map((file) => `  ${file}\n`), "-D reflaxe_ruby_namespace_root=<Module>"]) {
      if (!result.stderr.includes(snippet)) fail(label, `the warning lacks ${JSON.stringify(snippet)}:\n${result.stderr}`);
    }
  }
}

// 4. The static initializers of Main itself can be deferred. `ruby main.rb`
// must then still load main.rb as a required file: the script frame is not a
// file that Ruby is requiring.
const deferredMainFiles = {
  "Main.hx": "class Main {\n  public static var a:Int = Peer.b + 1;\n  public static var k:Int = 3;\n  static function main():Void {\n    Sys.println(\"a=\" + a + \" k=\" + k + \" b=\" + Peer.b + \" seen=\" + Peer.seen);\n  }\n}\n",
  "Peer.hx": "class Peer {\n  public static var b:Int = 20;\n  public static var seen:String = Std.string(Main.k);\n}\n",
};
const deferredMainExpected = oracle("deferred_main_oracle", deferredMainFiles);
const deferredMain = compile("deferred_main", deferredMainFiles, ["-main", "Main"]);
if (deferredMain.status !== 0) {
  fail("deferred_main", "expected the compile to pass.", deferredMain);
} else if (deferredMainExpected != null) {
  const out = join(generatedRoot, "deferred_main", "out");
  expectText("deferred_main main.rb", join(out, "main.rb"), ["def self.__hx_static_init", 'require_relative "hx_loader" unless caller_locations.any?']);
  expectRuby("deferred_main: ruby run.rb", [join(out, "run.rb")], deferredMainExpected);
  expectRuby("deferred_main: ruby main.rb (absolute path)", [join(out, "main.rb")], deferredMainExpected);
  expectRuby("deferred_main: ruby main.rb (relative path)", ["main.rb"], deferredMainExpected, out);
  expectRuby("deferred_main: require main", ["-e", `require ${JSON.stringify(join(out, "main"))}; Main.main`], deferredMainExpected);
}

// 5. One class file first, then the program. A file of these classes needs a
// deferred class above its class line, or has private types in nested files,
// or both; "superclass mismatch" and NameError are the faults to find.
for (const [fixture, files] of [
  ["private_type_loading", ["cat", "main", "station", "taken", "zoo/dog", "zoo/dog_private/mammal", "zoo/kennel"]],
  ["area_static_init", ["child", "machine", "nested"]],
]) {
  const sourceRoot = join(root, "test", "differential", fixture);
  const expected = oracleSources(fixture, sourceRoot);
  const result = compileSources(fixture, sourceRoot, ["-main", "Main"]);
  if (result.status !== 0) {
    fail(fixture, "expected the compile to pass.", result);
  } else if (expected != null) {
    const out = join(generatedRoot, fixture, "out");
    for (const file of files) {
      expectRuby(`${fixture}: ${file}.rb first`, ["-e", `require ${JSON.stringify(join(out, file))}; require ${JSON.stringify(join(out, "run"))}`], expected);
    }
  }
}

// 6. A Haxe type cannot own a file that the compiler writes itself.
const wayOut = 'Rename the type, or give it a different Ruby name with @:native("...").';
const negativeCases = [
  {
    name: "type_named_like_the_loader",
    files: { "HxLoader.hx": "class HxLoader {\n  public static var value:Int = 1;\n}\n" },
    entry: ["HxLoader"],
    expected: ["Type `HxLoader` compiles to the Ruby file `hx_loader.rb`, but the compiler writes the loader of the generated files to that file.", wayOut, "HxLoader.hx:1:"],
  },
  {
    name: "type_named_like_the_loader_with_main",
    files: { "Main.hx": "class Hx_Loader {\n  public function new() {}\n}\nclass Main {\n  static function main():Void {\n    new Hx_Loader();\n  }\n}\n" },
    entry: ["-main", "Main"],
    expected: ["Type `Hx_Loader` compiles to the Ruby file `hx_loader.rb`", wayOut],
  },
  {
    name: "type_named_like_the_runner",
    files: { "Main.hx": "class Run {\n  public function new() {}\n}\nclass Main {\n  static function main():Void {\n    new Run();\n  }\n}\n" },
    entry: ["-main", "Main"],
    expected: ["Type `Run` compiles to the Ruby file `run.rb`, but the compiler writes the runner that calls Main.main to that file.", wayOut, "Main.hx:1:"],
  },
];
for (const testCase of negativeCases) {
  const result = compile(testCase.name, testCase.files, testCase.entry);
  const output = `${result.stdout}${result.stderr}`;
  if (result.status === 0) {
    fail(testCase.name, "expected the compile to fail.");
    continue;
  }
  for (const expected of testCase.expected) {
    if (!output.includes(expected)) fail(testCase.name, `diagnostic lacks ${JSON.stringify(expected)}. Got:\n${output}`);
  }
}

// 7. The names stay free where the compiler does not write them: a library
// build has no run.rb, and a type in a package has another path.
const positive = compile("free_names", {
  "Run.hx": "class Run {\n  public static var value:Int = 1;\n}\n",
  "tools/HxLoader.hx": "package tools;\nclass HxLoader {\n  public static var value:Int = Run.value + 1;\n}\n",
}, ["Run", "tools.HxLoader"]);
if (positive.status !== 0) {
  fail("free_names", "expected the compile to pass.", positive);
} else {
  const out = join(generatedRoot, "free_names", "out");
  expectRuby("free_names", ["-e", `require ${JSON.stringify(join(out, "hx_loader"))}; puts Run.value + Tools::HxLoader.value`], "3\n");
}

// 8. An output file can have the path of a Ruby library file (haxe_ruby-jlqg.40).
// `net.Http` keeps `net/http.rb`, and the output directory is then last on the
// load path, so `require "net/http"` in the output and in the host loads Ruby's
// library. Before, it loaded the Haxe class, and Net::HTTP did not exist.
const libraryPathFiles = {
  "net/Http.hx": "package net;\nclass Http {\n  public static function label():String {\n    return \"mine\";\n  }\n}\n",
  "Status.hx": "@:rubyRequire(\"net/http\")\n@:native(\"Net::HTTPResponse\")\nextern class Status {}\n",
  "Main.hx": "class Main {\n  static function main():Void {\n    Sys.println(net.Http.label());\n    var found:Class<Status> = Status;\n    Sys.println(found != null);\n  }\n}\n",
};
const libraryPath = compile("library_path", libraryPathFiles, ["-main", "Main"]);
if (libraryPath.status !== 0) {
  fail("library_path", "expected the compile to pass.", libraryPath);
} else {
  const out = join(generatedRoot, "library_path", "out");
  expectText("library_path loader", join(out, "hx_loader.rb"), ["$LOAD_PATH.push(__dir__)", 'require_relative "net/http"']);
  expectRuby("library_path: ruby run.rb", [join(out, "run.rb")], "mine\ntrue\n");
  expectRuby("library_path: a host that requires net/http and a generated file by name", ["-e", `require ${JSON.stringify(join(out, "hx_loader"))}; require "net/http"; require "main"; p Net::HTTP.instance_method(:request).owner, Net::Http.label`], 'Net::HTTP\n"mine"\n');
  expectText("other output stays first on the load path", join(generatedRoot, "free_names", "out", "hx_loader.rb"), ["$LOAD_PATH.unshift(__dir__)"]);
}

// 9. A class file on its own requires the Haxe-authored modules of its
// `@:rubyInclude` line (haxe_ruby-jlqg.114): the class body names them.
const mixinFiles = {
  "Loud.hx": "@:rubyModule(\"Loud\")\nclass Loud {\n  public function shout():String {\n    return \"loud\";\n  }\n}\n",
  "Speaker.hx": "@:rubyInclude(Loud)\nclass Speaker {\n  public function new() {}\n}\n",
};
const mixin = compile("mixin", mixinFiles, ["Loud", "Speaker"]);
if (mixin.status !== 0) {
  fail("mixin", "expected the compile to pass.", mixin);
} else {
  expectRuby("mixin: speaker.rb first", ["-e", `require ${JSON.stringify(join(generatedRoot, "mixin", "out", "speaker"))}; puts Speaker.new.shout`], "loud\n");
}

// 10. The exact output of an accepted difference. The differential lane lists
// static_init_dispatch_statics as different from the interpreter, and that
// entry would also hide a NameError (haxe_ruby-jlqg.44).
const dispatch = compileSources("dispatch_statics", join(root, "test", "differential", "static_init_dispatch_statics"), ["-main", "Main"]);
if (dispatch.status !== 0) {
  fail("dispatch_statics", "expected the compile to pass.", dispatch);
} else {
  expectRuby("dispatch_statics", [join(generatedRoot, "dispatch_statics", "out", "run.rb")], "impl3 fancy4\nwidget3\n3 4\n");
}

if (failures > 0) {
  console.error(`[ruby-loader] FAIL: ${failures} problem(s)`);
  process.exit(1);
}
console.log(`[ruby-loader] OK: library and program builds load through hx_loader.rb, main.rb runs standalone, and ${negativeCases.length} colliding types fail closed`);

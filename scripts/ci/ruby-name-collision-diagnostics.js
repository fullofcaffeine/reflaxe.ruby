#!/usr/bin/env node

"use strict";

/**
 * Negative-compile battery for Ruby name collisions.
 *
 * Why: two Haxe names can get one Ruby name. Before the allocators in
 * src/reflaxe/ruby/naming/RubyMemberNames.hx and
 * src/reflaxe/ruby/compiler/RubyOutputLayout.hx, the second member silently
 * replaced the first and the second type overwrote the first type's file.
 *
 * What it proves: each colliding pair stops the compile, under both profiles,
 * with a message that names both Haxe names, the Ruby name, and the way out
 * (`@:native`). It also proves the cases the allocator resolves on purpose
 * (underscore spellings, reserved Ruby method names, `@:native`, a property
 * with a backing field) still compile and get the documented Ruby names.
 *
 * The values these programs compute are checked by the differential lane
 * (test/differential/names_* and area_names_members), not here.
 */

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const generatedRoot = join(root, "test", ".generated", "ruby_name_collisions");
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
const profiles = ["ruby_first", "portable"];
const wayOut = 'Rename one of them, or give one an explicit Ruby name with @:native("...").';
const typeWayOut = 'Rename one of them, or give one a different Ruby name with @:native("...").';

if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for name-collision diagnostics.");
  process.exit(1);
}

rmSync(generatedRoot, { force: true, recursive: true });
mkdirSync(generatedRoot, { recursive: true });

const mainWith = (body) => `${body}\nclass Main {\n  static function main():Void {}\n}\n`;

// Each case: files to compile and the text the diagnostic must contain.
const negativeCases = [
  {
    name: "fields_camel_and_snake",
    files: { "Main.hx": mainWith("class CC {\n  public var fooBar = 1;\n  public var foo_bar = 2;\n  public function new() {}\n}") },
    expected: ["Members `fooBar` and `foo_bar` of CC both compile to the Ruby method name `foo_bar`.", wayOut, "Main.hx:3:"],
  },
  {
    name: "methods_camel_and_snake",
    files: { "Main.hx": mainWith("class CC {\n  public function new() {}\n  public function getX() return 3;\n  public function get_x() return 4;\n}") },
    expected: ["Members `getX` and `get_x` of CC both compile to the Ruby method name `get_x`.", wayOut, "Main.hx:4:"],
  },
  {
    name: "method_and_property_accessor",
    files: {
      "Main.hx": mainWith("class CC {\n  public var x(get, never):Int;\n  function get_x():Int return 1;\n  public function new() {}\n  public function getX():Int return 2;\n}"),
    },
    expected: ["Members `get_x` and `getX` of CC both compile to the Ruby method name `get_x`.", wayOut],
  },
  {
    name: "fields_case_only",
    files: { "Main.hx": mainWith("class Thing {\n  public var userId = 1;\n  public var userID = 2;\n  public function new() {}\n}") },
    expected: ["Members `userId` and `userID` of Thing both compile to the Ruby method name `user_id`.", wayOut],
  },
  {
    name: "statics_camel_and_snake",
    files: { "Main.hx": mainWith("class CC {\n  public static function fooBar() return 1;\n  public static function foo_bar() return 2;\n}") },
    expected: ["Static members `fooBar` and `foo_bar` of CC both compile to the Ruby method name `foo_bar`.", wayOut],
  },
  {
    name: "inherited_member",
    files: {
      "Main.hx": mainWith("class Base {\n  public function new() {}\n  public function fooBar() return 1;\n}\nclass Child extends Base {\n  public function foo_bar() return 2;\n}"),
    },
    expected: ["Members `fooBar` and `foo_bar` of Child both compile to the Ruby method name `foo_bar`.", wayOut, "Main.hx:6:"],
  },
  {
    name: "keyword_and_escaped_keyword",
    files: { "Main.hx": mainWith("class K {\n  public var nil = 1;\n  public var nil_ = 2;\n  public function new() {}\n}") },
    expected: ["Members `nil` and `nil_` of K both compile to the Ruby method name `nil_`.", wayOut],
  },
  {
    name: "reserved_and_escaped_reserved",
    files: { "Main.hx": mainWith("class K {\n  public function new() {}\n  public function hash() return 1;\n  public function hash_() return 2;\n}") },
    expected: ["Members `hash` and `hash_` of K both compile to the Ruby method name `hash_`.", wayOut],
  },
  {
    name: "native_names_collide",
    files: {
      "Main.hx": mainWith('class K {\n  public function new() {}\n  @:native("same") public function first() return 1;\n  @:native("same") public function second() return 2;\n}'),
    },
    expected: ["Members `first` and `second` of K both compile to the Ruby method name `same`."],
  },
  {
    name: "types_one_file",
    files: {
      "Main.hx": mainWith("class Foo_Bar {\n  public function new() {}\n}\nclass FooBar {\n  public function new() {}\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    new Foo_Bar();\n    new FooBar();\n  }"),
    },
    expected: ["Types `Foo_Bar` and `FooBar` both compile to the Ruby file `foo_bar.rb`.", typeWayOut],
    eitherOrder: ["Foo_Bar", "FooBar"],
  },
  {
    name: "types_one_constant",
    files: {
      "Main.hx": mainWith("class A_B {\n  public function new() {}\n}\nclass AB {\n  public function new() {}\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    new A_B();\n    new AB();\n  }"),
    },
    expected: ["both compile to the Ruby constant `AB`.", typeWayOut],
  },
  {
    name: "enum_and_class_one_file",
    files: {
      "Main.hx": mainWith("enum Foo_Bar {\n  One;\n}\nclass FooBar {\n  public function new() {}\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    new FooBar();\n    Sys.println(Foo_Bar.One);\n  }"),
    },
    expected: ["both compile to the Ruby file `foo_bar.rb`.", typeWayOut],
  },
  {
    name: "packaged_types_one_file",
    files: {
      "Main.hx": "class Main {\n  static function main():Void {\n    new app.Http_Client();\n    new app.HttpClient();\n  }\n}\n",
      "app/Http_Client.hx": "package app;\nclass Http_Client {\n  public function new() {}\n}\n",
      "app/HttpClient.hx": "package app;\nclass HttpClient {\n  public function new() {}\n}\n",
    },
    expected: ["both compile to the Ruby file `app/http_client.rb`.", typeWayOut],
  },
];

let failures = 0;
for (const testCase of negativeCases) {
  for (const profile of profiles) {
    const result = compileCase(`${testCase.name}_${profile}`, testCase.files, profile);
    const diagnostics = `${result.stdout}${result.stderr}`;
    if (result.status === 0) {
      console.error(`[ruby-name-collisions] ${testCase.name} [${profile}]: expected the compile to fail.`);
      failures += 1;
      continue;
    }
    for (const expected of testCase.expected) {
      if (!diagnostics.includes(expected) && !reversedPairMatches(testCase, expected, diagnostics)) {
        console.error(`[ruby-name-collisions] ${testCase.name} [${profile}]: diagnostic missing: ${expected}`);
        console.error(diagnostics);
        failures += 1;
      }
    }
  }
}

// Cases the allocator resolves. Each must compile under both profiles and
// emit the Ruby names the rules in RubyMemberNames.hx promise.
const positiveCases = [
  {
    name: "underscore_spellings",
    files: {
      "Main.hx": mainWith("class U {\n  public var _x = 1;\n  public var x = 2;\n  public function new() {}\n  public function _m() return 1;\n  public function m() return 2;\n  public function m_() return 3;\n  static function __fmt(s:String) return s;\n  public static function fmt(s:String) return __fmt(s);\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    var u = new U();\n    Sys.println(u._x + u.x + u._m() + u.m() + u.m_() + U.fmt(\"a\"));\n  }"),
    },
    file: "u.rb",
    expected: ["attr_accessor :_x", "attr_accessor :x", "def _m()", "def m()", "def m_()", "def self.__fmt(s)", "def self.fmt(s)", "self.__fmt(s)", "def self.__hx_ruby_names()"],
  },
  {
    name: "lone_underscore_member_keeps_default_name",
    files: {
      "Main.hx": mainWith("class U {\n  var _value = 1;\n  public var value(get, set):Int;\n  function get_value() return _value;\n  function set_value(v:Int) return _value = v;\n  public function new() {}\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    var u = new U();\n    u.value = 2;\n    Sys.println(u.value);\n  }"),
    },
    file: "u.rb",
    expected: ["attr_accessor :value", "def get_value()", "def set_value(v)"],
    forbidden: ["__hx_ruby_names", "attr_accessor :_value"],
  },
  {
    name: "reserved_object_methods",
    files: {
      "Main.hx": mainWith("class M {\n  public var hash = 1;\n  public function new() {}\n  public function initialize() return 1;\n  public function send(a:Int) return a;\n  public function toString() return \"m\";\n  public static function name() return \"n\";\n  public static function new_() return 1;\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    var m = new M();\n    Sys.println(m.hash + m.initialize() + m.send(1) + M.new_() + M.name() + m.toString());\n  }"),
    },
    file: "m.rb",
    expected: [
      "attr_accessor :hash_",
      "def initialize()",
      "def initialize_()",
      "def send_(a)",
      "def to_string()",
      "def self.name_()",
      "def self.new_()",
      '{instance: {"hash" => "hash_", "initialize" => "initialize_", "send" => "send_"}, static: {"name" => "name_", "new_" => "new_"}}',
    ],
    forbidden: ["def send(a)", "def self.name()", "def self.new()"],
  },
  {
    name: "native_separates_members",
    files: {
      "Main.hx": mainWith('class CC {\n  public var fooBar = 1;\n  @:native("foo_bar_snake") public var foo_bar = 2;\n  public function new() {}\n  @:native("hash") public function hash():Int return 7;\n}')
        .replace("static function main():Void {}", "static function main():Void {\n    var c = new CC();\n    Sys.println(c.fooBar + c.foo_bar + c.hash());\n  }"),
    },
    file: "cc.rb",
    expected: ["attr_accessor :foo_bar", "attr_accessor :foo_bar_snake", "def hash()"],
    forbidden: ["__hx_ruby_names"],
  },
  {
    name: "interface_name_wins",
    files: {
      "Main.hx": mainWith("interface Named {\n  function m():Int;\n  function hash():Int;\n}\nclass Impl implements Named {\n  public function new() {}\n  public function _m():Int return 1;\n  public function m():Int return 2;\n  public function hash():Int return 3;\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    var n:Named = new Impl();\n    Sys.println(n.m() + n.hash() + new Impl()._m());\n  }"),
    },
    file: "impl.rb",
    expected: ["def _m()", "def m()", "def hash_()", '{instance: {"_m" => "_m", "hash" => "hash_"}, static: {}}'],
  },
  {
    // An override of a member that an extern (Ruby) parent declares is Ruby's
    // own method and keeps its name.
    name: "extern_parent_member_keeps_ruby_name",
    files: {
      "Main.hx": mainWith('@:native("StandardError")\nextern class RubyError {\n  function new(?message:String);\n  function inspect():String;\n}\nclass MyError extends RubyError {\n  public function new() {\n    super("mine");\n  }\n  override public function inspect():String return "my error";\n  public function freeze():Int return 1;\n}')
        .replace("static function main():Void {}", "static function main():Void {\n    var e = new MyError();\n    Sys.println(e.inspect() + e.freeze());\n  }"),
    },
    file: "my_error.rb",
    expected: ["def inspect()", "def freeze_()"],
    forbidden: ["def inspect_()"],
  },
  {
    name: "core_constant_types",
    files: {
      "Main.hx": mainWith("class Queue {\n  public function new() {}\n}\nclass Set {\n  public function new() {}\n}")
        .replace("static function main():Void {}", "static function main():Void {\n    new Queue();\n    new Set();\n  }"),
    },
    file: "hx_set.rb",
    expected: ["class Set_"],
    alsoFile: { path: "queue.rb", expected: ["class Queue_"] },
  },
];

for (const testCase of positiveCases) {
  for (const profile of profiles) {
    const label = `${testCase.name} [${profile}]`;
    const result = compileCase(`${testCase.name}_${profile}`, testCase.files, profile);
    if (result.status !== 0) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
      console.error(`[ruby-name-collisions] ${label}: expected the compile to pass.`);
      failures += 1;
      continue;
    }
    const outputRoot = join(generatedRoot, `${testCase.name}_${profile}`, "out");
    failures += checkFile(label, join(outputRoot, testCase.file), testCase.expected, testCase.forbidden ?? []);
    if (testCase.alsoFile) {
      failures += checkFile(label, join(outputRoot, testCase.alsoFile.path), testCase.alsoFile.expected, []);
    }
    const run = spawnSync("ruby", [join(outputRoot, "run.rb")], { cwd: root, encoding: "utf8" });
    if (run.status !== 0) {
      process.stderr.write(run.stderr);
      console.error(`[ruby-name-collisions] ${label}: generated Ruby did not run.`);
      failures += 1;
    }
  }
}

if (failures > 0) {
  console.error(`[ruby-name-collisions] FAIL: ${failures} problem(s)`);
  process.exit(1);
}
console.log(`[ruby-name-collisions] OK: ${negativeCases.length} collisions fail closed and ${positiveCases.length} resolved cases keep their Ruby names, under ${profiles.length} profiles`);

function checkFile(label, path, expected, forbidden) {
  if (!existsSync(path)) {
    console.error(`[ruby-name-collisions] ${label}: missing generated file ${path}`);
    return 1;
  }
  const source = readFileSync(path, "utf8");
  let problems = 0;
  for (const text of expected) {
    if (!source.includes(text)) {
      console.error(`[ruby-name-collisions] ${label}: ${path} does not contain: ${text}`);
      problems += 1;
    }
  }
  for (const text of forbidden) {
    if (source.includes(text)) {
      console.error(`[ruby-name-collisions] ${label}: ${path} must not contain: ${text}`);
      problems += 1;
    }
  }
  if (problems > 0) console.error(source);
  return problems;
}

// The compiler visits types in an order this test does not fix, so a type
// diagnostic may name the pair in either order.
function reversedPairMatches(testCase, expected, diagnostics) {
  if (!testCase.eitherOrder) return false;
  const [first, second] = testCase.eitherOrder;
  return diagnostics.includes(expected.replace(`\`${first}\` and \`${second}\``, `\`${second}\` and \`${first}\``));
}

function compileCase(name, files, profile) {
  const caseRoot = join(generatedRoot, name);
  const sourceRoot = join(caseRoot, "src");
  const outputRoot = join(caseRoot, "out");
  for (const [relativePath, source] of Object.entries(files)) {
    const path = join(sourceRoot, relativePath);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, source);
  }
  return spawnSync("haxe", [
    "-D", `ruby_output=${outputRoot}`,
    "-D", "reflaxe_runtime",
    "-D", `reflaxe_ruby_profile=${profile}`,
    "-cp", join(root, "src"),
    "-cp", sourceRoot,
    "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", "Main",
  ], {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
}

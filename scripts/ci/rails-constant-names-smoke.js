#!/usr/bin/env node

// Generated types whose Ruby constant Zeitwerk cannot derive from the file name.
//
// A type named like a Ruby constant gets a trailing underscore (`Signal_` in
// `signal.rb`), and an acronym keeps its capitals (`HTTPClient` in
// `http_client.rb`). Rails did not find these constants (haxe_ruby-jlqg.112).
// The build now writes config/initializers/railshx_constant_names.rb
// (reflaxe.ruby.rails.RailsConstantNames). `test:rails-autoload` runs this:
//   1. Every name in RubyNaming.RESERVED_CONSTANTS, as a class, an enum, an
//      interface, an abstract, a private type, a package, and a root type,
//      loads through a Zeitwerk loader that uses the generated initializer.
//   2. test/fixtures/rails_constant_names boots in a real Rails application,
//      with eager loading and without: classes, a model named Process with its
//      associations and keys, a job, a controller, and a file of the
//      application with the base name of a generated file. REQUIRE_RAILS=1
//      makes this boot mandatory.
//   3. A build without such a type gets no initializer.

const { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "fixtures", "rails_constant_names");
const generatedRoot = join(root, "test", ".generated", "rails_constant_names");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const initializerPath = "config/initializers/railshx_constant_names.rb";

rmSync(generatedRoot, { force: true, recursive: true });
verifyEveryReservedName();
verifyRailsApplication();
verifyNoInitializer();
verifyWarnings();
console.log("[rails-constant-names] OK");

function verifyEveryReservedName() {
  const naming = readFileSync(join(root, "src", "reflaxe", "ruby", "naming", "RubyNaming.hx"), "utf8");
  const list = naming.slice(naming.indexOf("RESERVED_CONSTANTS = ["));
  const names = [...list.slice(0, list.indexOf("];")).matchAll(/"([^"]+)"/g)].map((match) => match[1]);
  if (names.length < 90) {
    fail(`found only ${names.length} names in RubyNaming.RESERVED_CONSTANTS.`);
  }
  // A package is a Haxe lower-case name: `basicObject` gives the module BasicObject_.
  const packageOf = (name) => (name === name.toUpperCase() ? name.toLowerCase() : name.charAt(0).toLowerCase() + name.slice(1));
  // `class` is a Haxe keyword, so it is no package. Haxe itself owns these names at the root.
  const haxeRoot = ["Array", "Class", "Date", "Float", "String"];
  const sourceRoot = join(generatedRoot, "all", "src");
  const write = (path, text) => {
    const file = join(sourceRoot, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, text);
  };
  const values = [];
  const use = (path) => values.push(`Std.string(${path})`);
  for (const name of names) {
    write(`classes/${name}.hx`, `package classes;\nclass ${name} {\n  public static var v:Int = 1;\n}\n`);
    use(`classes.${name}.v`);
    write(`enums/${name}.hx`, `package enums;\nenum ${name} {\n  One;\n}\n`);
    use(`enums.${name}.One`);
    write(`interfaces/${name}.hx`, `package interfaces;\ninterface ${name} {\n  function f():Int;\n}\n`);
    write(`interfaces/${name}User.hx`, `package interfaces;\nclass ${name}User implements interfaces.${name} {\n  public function new() {}\n  public function f():Int return 2;\n}\n`);
    use(`new interfaces.${name}User().f()`);
    write(`abstracts/${name}.hx`, `package abstracts;\nabstract ${name}(Int) {\n  public function new(v:Int) this = v;\n  public function twice():Int return this * 2;\n}\n`);
    use(`new abstracts.${name}(2).twice()`);
    write(`privates/Of${name}.hx`, `package privates;\nclass Of${name} {\n  public static function make():Int return new ${name}().v;\n}\nprivate class ${name} {\n  public var v:Int = 3;\n  public function new() {}\n}\n`);
    use(`privates.Of${name}.make()`);
    if (name !== "Class") {
      write(`packs/${packageOf(name)}/Leaf.hx`, `package packs.${packageOf(name)};\nclass Leaf {\n  public static var v:Int = 4;\n}\n`);
      use(`packs.${packageOf(name)}.Leaf.v`);
    }
    if (!haxeRoot.includes(name)) {
      write(`${name}.hx`, `class ${name} {\n  public static var v:Int = 5;\n}\n`);
      use(`Main.root${name}()`);
    }
  }
  const rootFunctions = names.filter((name) => !haxeRoot.includes(name)).map((name) => `  public static function root${name}():Int return ${name}.v;\n`);
  write("Main.hx", `class Main {\n${rootFunctions.join("")}  static function main():Void {\n${values.map((value) => `    Sys.println(${value});\n`).join("")}  }\n}\n`);

  const outputDir = join(generatedRoot, "all", "out");
  compile(sourceRoot, outputDir);
  const oracle = run("haxe", ["-cp", sourceRoot, "-main", "Main", "--interp"]);
  const zeitwerk = run("ruby", [join(fixtureDir, "verify_all.rb"), outputDir]);
  if (zeitwerk.status === 3) {
    console.log("[rails-constant-names] the zeitwerk gem is not installed; skipped the check of every reserved name.");
  } else if (zeitwerk.status !== 0 || oracle.status !== 0 || zeitwerk.stdout !== oracle.stdout) {
    process.stderr.write(oracle.stderr + zeitwerk.stderr);
    fail("Zeitwerk did not load every reserved name, or the program does not print what the Haxe interpreter prints.");
  }
}

function verifyRailsApplication() {
  const outputDir = join(generatedRoot, "app", "out");
  compile(join(fixtureDir, "src_haxe"), outputDir, ["models", "controllers", "jobs", "routes"]);
  const manifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
  if (!manifest.outputs.some((entry) => entry.output === initializerPath)) {
    fail(`the ownership manifest does not record ${initializerPath}.`);
  }
  cpSync(join(fixtureDir, "rails"), outputDir, { recursive: true });

  const matrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
  const railsVersion = matrix.railsHx.verifiedRuntime.railsVersion;
  const gemfile = join(generatedRoot, "Gemfile");
  writeFileSync(gemfile, `source "https://rubygems.org"\n\ngem "rails", "${railsVersion}"\ngem "sqlite3", "~> 2.10", ">= 2.10.2"\n`);
  const env = { ...process.env, BUNDLE_GEMFILE: gemfile, DATABASE_URL: "sqlite3::memory:" };
  if (run("bundle", ["check"], env).status !== 0) {
    if (!requireRails) {
      console.log(`[rails-constant-names] Rails ${railsVersion} with SQLite is not installed; skipped the boot. REQUIRE_RAILS=1 makes it mandatory.`);
      return;
    }
    const install = run("bundle", ["install"], env);
    if (install.status !== 0) {
      process.stdout.write(install.stdout + install.stderr);
      fail("bundle install failed.");
    }
  }
  for (const mode of ["eager", "autoload"]) {
    const boot = run("bundle", ["exec", "ruby", join(fixtureDir, "verify.rb"), outputDir, mode], env);
    const expected = "signal 3\nLow\nreport\nget\nmethodCoin\n1\ncmp\nclass init: Interrupt job\n";
    if (boot.status !== 0 || boot.stdout !== expected) {
      process.stdout.write(boot.stdout);
      process.stderr.write(boot.stderr);
      fail(`the Rails application (${mode}) could not use the generated types.`);
    }
  }
  console.log(`[rails-constant-names] Rails ${railsVersion} loaded the generated types with eager loading and without.`);
}

function verifyNoInitializer() {
  const outputDir = join(generatedRoot, "plain", "out");
  compile(join(root, "examples", "rails_autoload"), outputDir);
  if (existsSync(join(outputDir, initializerPath))) {
    fail(`${initializerPath} must exist only when a build has a constant that Zeitwerk cannot derive.`);
  }
}

// Two programs that no initializer can make work. Each compiled before, so it gets a warning.
function verifyWarnings() {
  const sourceRoot = join(generatedRoot, "warnings", "src");
  const files = {
    "Main.hx": "class Main {\n  static function main():Void {\n    Sys.println(HTTP.v + http.Leaf.v);\n  }\n}\n",
    "HTTP.hx": "class HTTP {\n  public static var v:Int = 1;\n}\n",
    "http/Leaf.hx": "package http;\nclass Leaf {\n  public static var v:Int = 2;\n}\n",
    "controllers/signal/ReportsController.hx":
      "package controllers.signal;\n@:railsController\nclass ReportsController extends rails.action_controller.Base {\n  static final lifecycle = [];\n  public function index():Void {}\n}\n",
    "routes/AppRoutes.hx":
      "package routes;\nimport controllers.signal.ReportsController;\nimport rails.macros.RoutesDsl.*;\n@:railsRoutes\nclass AppRoutes {\n  static final routes = {\n    get(\"reports\", to(ReportsController, index));\n  };\n}\n",
  };
  for (const [path, text] of Object.entries(files)) {
    const file = join(sourceRoot, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, text);
  }
  const { stdout, stderr } = compile(sourceRoot, join(generatedRoot, "warnings", "out"), ["routes"]);
  for (const expected of [
    /Warning : Rails can load only one of the Ruby constants (HTTP and Http|Http and HTTP): a type and a package share the path app\/lib\/railshx\/generated\/http,/,
    /ReportsController\.hx:3: .*Warning : Rails cannot dispatch a request to controllers\.signal\.ReportsController: it makes the constant Signal::ReportsController from the route, and the class is Signal_::ReportsController/,
  ]) {
    if (!expected.test(stdout + stderr)) {
      process.stdout.write(stdout + stderr);
      fail(`missing the warning ${expected}.`);
    }
  }
}

function compile(sourceRoot, outputDir, packages = []) {
  const result = run("haxe", [
    "-D", `ruby_output=${outputDir}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_rails",
    "-cp", join(root, "src"),
    "-cp", sourceRoot,
    "-cp", reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx"))),
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    ...packages.flatMap((name) => ["--macro", `include("${name}")`]),
    "-main", "Main",
  ]);
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`${sourceRoot} did not compile.`);
  }
  return result;
}

function run(command, args, env = process.env) {
  return spawnSync(command, args, { cwd: root, encoding: "utf8", env });
}

function fail(message) {
  console.error(`[rails-constant-names] ${message}`);
  process.exit(1);
}

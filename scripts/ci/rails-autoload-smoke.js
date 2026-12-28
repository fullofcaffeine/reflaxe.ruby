#!/usr/bin/env node

// Rails autoload smoke.
//
// The committed snapshots (test/snapshots/m1/rails_autoload) show the output
// shape. This smoke adds what a snapshot cannot show:
//   1. The Rails-native file set, and no legacy `app/haxe_gen` output.
//   2. Static initializers load without a loader file: a generated file
//      requires what its initializers can run, by real output paths, and
//      never a file that Rails mode did not emit (`admin.Limits` is inlined).
//   3. `ruby run.rb` prints what the Haxe interpreter prints (expected.stdout).
//   4. With the `zeitwerk` gem installed, every generated constant loads
//      through a Zeitwerk loader, each one first in its own process.
//   5. Negative fixture: a static initializer in a load cycle must fail the
//      compile (test/fixtures/rails_autoload/invalid_static_cycle).
//   6. Private types of a module (test/differential/private_type_loading), which
//      reopen their class or are in a module beside it: run.rb and Zeitwerk.
//   7. `static function __init__`: it runs at the end of the class body, in
//      every load order; one that could stop a class from loading is left out
//      with a warning (test/fixtures/rails_autoload/class_init).
//   8. Two classes whose static initializers always use each other get a
//      warning, and an error with the strict define (certain_static_cycle).
//      No Rails load order can load them.
//   9. Constants that Zeitwerk cannot derive from a file name, in their own
//      script: rails-constant-names-smoke.js.

const { existsSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "rails_autoload");
const invalidOutputDir = join(root, "test", ".generated", "rails_autoload_invalid_out");
const privateOutputDir = join(root, "test", ".generated", "rails_autoload_private_types");
const generatedRoot = join(outputDir, "app", "lib", "railshx", "generated");

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

rmSync(outputDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });
rmSync(privateOutputDir, { force: true, recursive: true });

if (!compileWithFirstAvailableReflaxe(outputDir, join(root, "examples", "rails_autoload"))) {
  console.error("Unable to compile rails_autoload through Reflaxe.");
  process.exit(1);
}

for (const file of [
  "app/lib/railshx/generated/admin/todo_defaults.rb",
  "app/lib/railshx/generated/admin/todo_item.rb",
  "app/lib/railshx/generated/main.rb",
  "app/lib/railshx/generated/rules/title_rules.rb",
  "app/lib/railshx/generated/rules/words.rb",
  "app/lib/railshx/runtime/hxruby/core.rb",
  "run.rb",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    console.error(`Expected Rails output file missing: ${fullPath}`);
    process.exit(1);
  }
}

for (const legacyFile of [
  // `admin.Limits` has only static inline functions: no file, and no require of one.
  "app/lib/railshx/generated/admin/limits.rb",
  "app/haxe_gen/admin/todo_item.rb",
  "app/haxe_gen/hxruby/core.rb",
  "app/haxe_gen/main.rb",
  "config/initializers/hxruby_autoload.rb",
]) {
  const fullPath = join(outputDir, legacyFile);
  if (existsSync(fullPath)) {
    console.error(`Rails autoload smoke should not emit legacy haxe_gen/autoload file: ${fullPath}`);
    process.exit(1);
  }
}

const todoRuby = readFileSync(join(outputDir, "app", "lib", "railshx", "generated", "admin", "todo_item.rb"), "utf8");
for (const expected of ["module Admin", "class TodoItem", "attr_accessor :title"]) {
	if (!todoRuby.includes(expected)) {
		console.error(`Rails autoload file is missing expected constant shape: ${expected}`);
    process.exit(1);
	}
}

const defaultsRuby = readFileSync(join(generatedRoot, "admin", "todo_defaults.rb"), "utf8");
const defaultsRequires = defaultsRuby.split("\n").filter((line) => line.startsWith("require_relative "));
// The file calls an HXRuby helper, so the hxruby runtime comes first.
const expectedRequires = [
  'require_relative "../../runtime/hxruby/core"',
  'require_relative "../rules/title_rules"',
  'require_relative "../rules/words"',
];
if (JSON.stringify(defaultsRequires) !== JSON.stringify(expectedRequires)) {
  console.error(`expected: ${JSON.stringify(expectedRequires)}`);
  console.error(`actual:   ${JSON.stringify(defaultsRequires)}`);
  console.error("admin/todo_defaults.rb must require exactly the hxruby runtime and the emitted files that its static initializers can run.");
  process.exit(1);
}
assertOrdered(defaultsRuby, ["def self.describe()", "@title = Rules::TitleRules.fallback()", "@summary = Admin::TodoDefaults.describe()"]);

const runRuby = readFileSync(join(outputDir, "run.rb"), "utf8");
assertOrdered(runRuby, [
  'require_relative "app/lib/railshx/runtime/hxruby/core"',
  'require_relative "app/lib/railshx/generated/admin/todo_defaults"',
  'require_relative "app/lib/railshx/generated/admin/todo_item"',
  'require_relative "app/lib/railshx/generated/main"',
]);

const actual = run("ruby", [join(outputDir, "run.rb")]).stdout;
const expected = readFileSync(join(root, "test", "fixtures", "rails_autoload", "expected.stdout"), "utf8");

if (actual !== expected) {
  console.error("rails_autoload stdout mismatch");
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual)}`);
  process.exit(1);
}

// Requiring the class first exercises its mixin dependency without a loader.
run("ruby", [
  "-r", join(generatedRoot, "admin", "todo_item"),
  "-e", 'abort "TodoItem lost its marker module" unless Admin::TodoItem < Admin::Trackable',
]);
verifyWithZeitwerk(outputDir, ["Admin::TodoDefaults", "Admin::TodoItem", "Admin::Trackable", "Rules::TitleRules", "Rules::Words", "Main"]);

const privateFixture = join(root, "test", "differential", "private_type_loading");
if (!compileWithFirstAvailableReflaxe(privateOutputDir, privateFixture)) {
  console.error("Unable to compile private_type_loading in Rails mode.");
  process.exit(1);
}
const privateOracle = run("haxe", ["-cp", privateFixture, "-main", "Main", "--interp"]).stdout;
const privateActual = run("ruby", [join(privateOutputDir, "run.rb")]).stdout;
if (privateActual !== privateOracle) {
  console.error("private_type_loading: Rails output and the Haxe interpreter print different text.");
  console.error(`expected: ${JSON.stringify(privateOracle)}`);
  console.error(`actual:   ${JSON.stringify(privateActual)}`);
  process.exit(1);
}
// A namespace alone lets FirstStep.run work, but the class loses its
// inherited interface if Rails mode drops the empty Plan declaration.
run("ruby", [
  "-r", join(privateOutputDir, "app", "lib", "railshx", "generated", "plan", "first_step"),
  "-e", 'abort "FirstStep lost its inherited Step interface" unless Plan::FirstStep.new.is_a?(Plan::Step)',
]);
verifyWithZeitwerk(privateOutputDir, [
  "Plan::FirstStep",
  "Main",
  "Cat",
  "Taken",
  "Zoo::Dog",
  "Zoo::DogPrivate::Animal",
  "Zoo::DogPrivate::Puppy",
  "Zoo::Kennel",
  "Zoo::Kennel::Counted",
  "Station",
  "Station::Train",
  "Station::Mode",
]);

const negative = compileWithFirstAvailableReflaxe(
  invalidOutputDir,
  join(root, "test", "fixtures", "rails_autoload", "invalid_static_cycle"),
  { expectFailure: true },
);
const cycleDiagnostic =
  /shapes\/Shape\.hx:6: characters 2-50 : Static initializer of shapes\.Shape\.fallback uses shapes\.Circle, and shapes\.Circle needs shapes\.Shape loaded first .*Rails loads each class file on first use.*Compute the value on first use instead/;
if (negative.status === 0) {
  console.error("Expected a static initializer in a load cycle to fail compilation in Rails mode.");
  process.exit(1);
}
if (!cycleDiagnostic.test(negative.stderr + negative.stdout)) {
  process.stdout.write(negative.stdout);
  process.stderr.write(negative.stderr);
  console.error("The static-initializer cycle failed for an unexpected reason.");
  process.exit(1);
}

const classInitOutputDir = join(root, "test", ".generated", "rails_autoload_class_init");
rmSync(classInitOutputDir, { force: true, recursive: true });
const classInit = compileWithFirstAvailableReflaxe(classInitOutputDir, join(root, "test", "fixtures", "rails_autoload", "class_init"));
const classInitRun = classInit ? run("ruby", [join(classInitOutputDir, "run.rb")], { allowFailure: true }) : null;
const classInitWarning = /Warning : `__init__` of Base is not written to the Rails output: it uses Kid, and Kid needs Base loaded first\./;
if (!classInit || classInitRun.stdout !== "A init true,A.v,B init true,B.v\nA.v B.v kid\n" || !classInitWarning.test(classInit.stderr + classInit.stdout)) {
  process.stdout.write(`${classInit?.stdout}${classInitRun?.stdout}`);
  process.stderr.write(`${classInit?.stderr}${classInitRun?.stderr}`);
  console.error("class_init: `__init__` did not run in the Rails output as expected.");
  process.exit(1);
}
verifyWithZeitwerk(classInitOutputDir, ["A", "B", "Base", "Kid", "Log", "Main"]);
const baseRuby = readFileSync(join(classInitOutputDir, "app", "lib", "railshx", "generated", "base.rb"), "utf8");
if (/require_relative|__hx_class_init/.test(baseRuby)) {
  console.error(`class_init: the \`__init__\` of Base is left out, so base.rb must not load anything for it:\n${baseRuby}`);
  process.exit(1);
}

const certainOutputDir = join(root, "test", ".generated", "rails_autoload_certain_cycle");
const certainFixture = join(root, "test", "fixtures", "rails_autoload", "certain_static_cycle");
const certainDiagnostic = /pair\/Left\.hx:\d+: characters \d+-\d+ : (Warning : )?Static initializers need each other: pair\.Left\.total uses pair\.Right, and pair\.Right\.copy uses pair\.Left\./;
for (const strict of [false, true]) {
  rmSync(certainOutputDir, { force: true, recursive: true });
  const defines = strict ? ["reflaxe_ruby_strict_rails_load_cycles"] : [];
  const certain = compileWithFirstAvailableReflaxe(certainOutputDir, certainFixture, { expectFailure: true, defines });
  const match = certainDiagnostic.exec(certain.stderr + certain.stdout);
  if ((certain.status !== 0) !== strict || !match || (match[1] == null) !== strict) {
    process.stdout.write(certain.stdout);
    process.stderr.write(certain.stderr);
    console.error(`Expected ${strict ? "an error" : "a warning"} for two classes whose static initializers use each other in Rails mode.`);
    process.exit(1);
  }
}

const names = run(process.execPath, [join(root, "scripts", "ci", "rails-constant-names-smoke.js")]);
process.stdout.write(names.stdout);

console.log("[rails-autoload] OK");

// Zeitwerk is what loads this tree in a Rails application. Each constant is
// touched first in a fresh process, so every load order is covered.
function verifyWithZeitwerk(outputDir, names) {
  const generatedRoot = join(outputDir, "app", "lib", "railshx", "generated");
  const probe = [
    'require "zeitwerk"',
    "root, runtime, name = ARGV",
    "require runtime",
    "loader = Zeitwerk::Loader.new",
    "loader.push_dir(root)",
    "loader.setup",
    "Object.const_get(name)",
    "loader.eager_load",
  ].join("\n");
  if (run("ruby", ["-e", 'require "zeitwerk"'], { allowFailure: true }).status !== 0) {
    console.log("[rails-autoload] zeitwerk gem not installed; skipped the Zeitwerk load-order check.");
    return;
  }
  const runtime = join(outputDir, "app", "lib", "railshx", "runtime", "hxruby", "core.rb");
  for (const name of names) {
    const result = run("ruby", ["-e", probe, generatedRoot, runtime, name], { allowFailure: true });
    if (result.status !== 0) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
      console.error(`Zeitwerk could not load the generated tree when ${name} loads first.`);
      process.exit(1);
    }
  }
}

function compileWithFirstAvailableReflaxe(targetDir, classPath, options = {}) {
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    const result = run("haxe", [
      "-D",
      `ruby_output=${targetDir}`,
      "-D",
      "reflaxe_runtime",
      "-D",
      "reflaxe_ruby_rails",
      ...(options.defines ?? []).flatMap((define) => ["-D", define]),
      "-cp",
      join(root, "src"),
      "-cp",
      classPath,
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      "Main",
    ], { allowFailure: true });
    if (result.status === 0 || options.expectFailure) {
      return result;
    }
    reportHaxeFailure(result);
  }
  return null;
}

function assertOrdered(haystack, needles) {
  let lastIndex = -1;
  for (const needle of needles) {
    const index = haystack.indexOf(needle);
    if (index === -1) {
      console.error(`Missing expected line: ${needle}`);
      process.exit(1);
    }
    if (index <= lastIndex) {
      console.error(`Line out of order: ${needle}`);
      process.exit(1);
    }
    lastIndex = index;
  }
}

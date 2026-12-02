#!/usr/bin/env node

// RailsHx std-support smoke.
//
// Rails mode writes only the compiled Haxe std types that the output refers
// to (reflaxe.ruby.rails.RailsStdSupport). The committed snapshots
// (test/snapshots/m1/rails_std_support) show the emitted file set. This smoke
// adds what a snapshot cannot show:
//   1. The file set is exact: referenced std types are present, natively
//      lowered std types and page copy do not pull files in, and nothing lands
//      in the legacy pack-relative location.
//   2. `ruby run.rb` prints what the Haxe interpreter prints (expected.stdout).
//      Before the fix this raised `uninitialized constant Haxe`.
//   3. verify.rb loads the output through the generated Rails initializer. With
//      Rails installed it also boots a real application with eager loading, so
//      Zeitwerk checks the layout. REQUIRE_RAILS=1 makes that boot mandatory.
//      verify.rb also proves the no-reopen rule: after the std files load,
//      Ruby's own Math and Date behave natively.
//   4. Negative fixture: a reference to compiler source under `reflaxe.*` must
//      fail the compile and name the type.

const { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "rails_std_support");
const outputDir = join(root, "test", ".generated", "rails_std_support");
const invalidOutputDir = join(root, "test", ".generated", "rails_std_support_invalid_out");
const bundleDir = join(root, "test", ".generated", "rails_std_support_bundle");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const stdRoot = "app/lib/railshx/runtime/haxe_std";

rmSync(outputDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source for the std-support smoke.");
}

compile(outputDir, { classPath: join(fixtureDir, "src_haxe"), main: "Main", includePackages: ["views"] });

const expectedStdFiles = [
  "haxe/ds/list.rb",
  "haxe/ds/list/list_iterator.rb",
  "haxe/ds/list/list_node.rb",
  "haxe/ds/option.rb",
  "haxe/ds/string_map.rb",
  "haxe/i_map.rb",
  "haxe/json.rb",
  "hx_date.rb",
  "hx_math.rb",
  "lambda.rb",
  "ruby/native_hash.rb",
  "ruby/native_hash_entry.rb",
  "ruby/native_iterator.rb",
];
const actualStdFiles = listFiles(join(outputDir, stdRoot));
if (JSON.stringify(actualStdFiles) !== JSON.stringify(expectedStdFiles)) {
  console.error(`expected: ${JSON.stringify(expectedStdFiles)}`);
  console.error(`actual:   ${JSON.stringify(actualStdFiles)}`);
  fail(`The compiled std file set under ${stdRoot} changed. A missing file breaks Rails at runtime; an extra file means an unused std type leaked into the app.`);
}
for (const file of [
  "app/lib/railshx/generated/main.rb",
  "app/lib/railshx/generated/services/inventory_report.rb",
  "app/lib/railshx/runtime/hxruby/core.rb",
  "app/lib/railshx/runtime/hxruby/data_define.rb",
  "app/views/inventory/_summary.html.erb",
  "config/initializers/railshx_haxe_std.rb",
  "run.rb",
]) {
  if (!existsSync(join(outputDir, file))) {
    fail(`Expected std-support output file missing: ${file}`);
  }
}
// Std files must not fall back to the pack-relative paths of a plain Ruby
// compile, where a Rails application would never load them.
for (const forbidden of ["haxe", "lambda.rb", "hx_math.rb", "ruby"]) {
  if (existsSync(join(outputDir, forbidden))) {
    fail(`Std output escaped the Rails runtime root: ${forbidden}`);
  }
}
// No std file may reopen a constant that Ruby or Rails already defines.
// Haxe Math and Date are written as HxMath and HxDate (verify.rb proves the
// native constants stay intact after the initializer runs).
for (const forbidden of ["math.rb", "date.rb"]) {
  if (existsSync(join(outputDir, stdRoot, forbidden))) {
    fail(`A std file reopens a Ruby constant: ${stdRoot}/${forbidden}`);
  }
}

const manifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
const owned = new Set(manifest.outputs.map((entry) => entry.output));
for (const file of [...expectedStdFiles.map((path) => `${stdRoot}/${path}`), "config/initializers/railshx_haxe_std.rb"]) {
  if (!owned.has(file)) {
    fail(`The ownership manifest does not record ${file}.`);
  }
}

const actual = run("ruby", [join(outputDir, "run.rb")]);
const expected = readFileSync(join(fixtureDir, "expected.stdout"), "utf8");
if (actual.status !== 0 || actual.stdout !== expected) {
  process.stderr.write(actual.stderr);
  console.error(`expected: ${JSON.stringify(expected)}`);
  console.error(`actual:   ${JSON.stringify(actual.stdout)}`);
  fail("run.rb did not reproduce the Haxe interpreter output.");
}

const stub = run("ruby", [join(fixtureDir, "verify.rb"), outputDir]);
process.stdout.write(stub.stdout);
if (stub.status !== 0) {
  process.stderr.write(stub.stderr);
  fail("The generated initializer did not load the std types.");
}

verifyWithRails();

const negative = compile(invalidOutputDir, {
  classPath: join(fixtureDir, "invalid_src"),
  main: "InvalidCompilerTypeMain",
  allowFailure: true,
});
if (negative.status === 0) {
  fail("Expected a reference to reflaxe.ruby.naming.RubyNaming to fail compilation in Rails mode.");
}
const diagnostic = /Rails output app\/lib\/railshx\/generated\/invalid_compiler_type_main\.rb refers to reflaxe\.ruby\.naming\.RubyNaming \(Ruby constant Reflaxe::Ruby::Naming::RubyNaming\), which RailsHx does not emit\..*Call them from a macro/;
if (!diagnostic.test(negative.stderr + negative.stdout)) {
  process.stdout.write(negative.stdout);
  process.stderr.write(negative.stderr);
  fail("The compiler-type reference failed for an unexpected reason.");
}

console.log("[rails-std-support] OK");

function verifyWithRails() {
  const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
  const railsVersion = supportMatrix.railsHx.verifiedRuntime.railsVersion;
  mkdirSync(bundleDir, { recursive: true });
  const gemfile = join(bundleDir, "Gemfile");
  writeFileSync(gemfile, ['source "https://rubygems.org"', "", `gem "rails", "${railsVersion}"`, ""].join("\n"));
  const env = { ...process.env, BUNDLE_GEMFILE: gemfile };
  if (run("bundle", ["check"], { env }).status !== 0) {
    if (!requireRails) {
      console.log(`[rails-std-support] Rails ${railsVersion} is not installed; skipped the eager-load boot after the stub check.`);
      console.log("[rails-std-support] Set REQUIRE_RAILS=1 to install it and make the boot mandatory.");
      return;
    }
    console.log(`[rails-std-support] Installing Rails ${railsVersion} because REQUIRE_RAILS=1.`);
    const install = run("bundle", ["install"], { env });
    if (install.status !== 0) {
      process.stdout.write(install.stdout);
      process.stderr.write(install.stderr);
      fail("bundle install failed for the Rails boot check.");
    }
  }
  const boot = run("bundle", ["exec", "ruby", join(fixtureDir, "verify.rb"), outputDir, "--rails"], { env });
  process.stdout.write(boot.stdout);
  if (boot.status !== 0) {
    process.stderr.write(boot.stderr);
    fail("A Rails application with eager loading could not use the generated std types.");
  }
}

function listFiles(directory) {
  const out = [];
  const walk = (current) => {
    for (const entry of readdirSync(current).sort()) {
      const path = join(current, entry);
      if (statSync(path).isDirectory()) {
        walk(path);
      } else {
        out.push(relative(directory, path).split("\\").join("/"));
      }
    }
  };
  if (existsSync(directory)) {
    walk(directory);
  }
  return out.sort();
}

function compile(targetDir, options) {
  const args = [
    "-D",
    `ruby_output=${targetDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_strict_examples",
    "-D",
    "reflaxe_ruby_rails",
    "-cp",
    join(root, "src"),
    "-cp",
    options.classPath,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
  ];
  for (const includePackage of options.includePackages ?? []) {
    args.push("--macro", `include("${includePackage}")`);
  }
  args.push("-main", options.main);
  const result = run("haxe", args);
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8", env: options.env ?? process.env });
  if (result.error) {
    fail(`${command} failed to start: ${result.error.message}`);
  }
  return result;
}

function fail(message) {
  console.error(`[rails-std-support] ${message}`);
  process.exit(1);
}

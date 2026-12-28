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
//   5. Application classes without a Ruby constant: a class with only static
//      inline functions is emitted when code still names it
//      (services.StockUnits). A template class used as a runtime value gets
//      a warning at the Haxe position, and a compile error with
//      -D reflaxe_ruby_strict_erased_values.
//   6. Template closures (views.TemplateNamesView): verify.rb renders Ruby
//      that the ordinary compiler lowered inside ERB code tags. The values
//      must match the Haxe interpreter: a renamed local keeps its suffix, a
//      closure local does not overwrite a partial local, a string literal is
//      not rewritten, `locals.limit` is the partial local, and a recursive
//      local function keeps its local.
//   7. `Type.typeof` (haxe_ruby-jlqg.106): the runtime helper gives a value of
//      the enum `ValueType`, which no generated text names. The differential
//      program runs in Rails mode, in both layouts and both profiles; a view
//      that is the only user renders; and a program that uses other `Type`
//      functions gets no enum file.
//   8. Std classes with static initializers (haxe_ruby-jlqg.107): see
//      verifyStaticInitializers.
//   9. Files that Rails loads without a runtime require (haxe_ruby-jlqg.76):
//      see verifyRuntimeReach.
//  10. Classes under `rails.*` (haxe_ruby-jlqg.46): see verifyDroppedFacades.

const { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { unreachableRuntimeUses } = require("./lib/runtime-reach");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "rails_std_support");
const outputDir = join(root, "test", ".generated", "rails_std_support");
const invalidOutputDir = join(root, "test", ".generated", "rails_std_support_invalid_out");
const typeofOutputDir = join(root, "test", ".generated", "rails_std_support_typeof");
const staticInitOutputDir = join(root, "test", ".generated", "rails_std_support_static_init");
const runtimeReachOutputDir = join(root, "test", ".generated", "rails_std_support_runtime_reach");
const droppedFacadeOutputDir = join(root, "test", ".generated", "rails_std_support_dropped_facade");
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
  "haxe/io/eof.rb",
  "haxe/io/error.rb",
  "haxe/io/input.rb",
  "haxe/json.rb",
  "hx_date.rb",
  "hx_math.rb",
  "int.rb",
  "lambda.rb",
  "ruby/native_hash.rb",
  "ruby/native_hash_entry.rb",
  "ruby/native_iterator.rb",
  "sys.rb",
  "sys/file_system.rb",
  "sys/io/file.rb",
  "sys/io/file_input.rb",
  "unicode_string/unicode_string_impl.rb",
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
  "app/lib/railshx/generated/services/stock_units.rb",
  "app/lib/railshx/runtime/hxruby/core.rb",
  "app/lib/railshx/runtime/hxruby/data_define.rb",
  "app/views/inventory/_names.html.erb",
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
for (const forbidden of ["haxe", "lambda.rb", "hx_math.rb", "ruby", "sys", "sys.rb"]) {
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

verifyWithRails(outputDir, []);
verifyTypeof();
verifyStaticInitializers();
verifyRuntimeReach();
verifyDroppedFacades();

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

// Major 1 keeps such code compiling (apps from earlier generators hold it in a
// Main that never runs), so the default is a warning.
const templateWarning = compile(invalidOutputDir, {
  classPath: join(fixtureDir, "invalid_src"),
  main: "InvalidTemplateValueMain",
  allowFailure: true,
});
const templateWarningText =
  /InvalidTemplateValueMain\.hx:11: characters 40-58 : Warning : \[RHX2076\] views\.ErasedTemplateView cannot be used as a runtime value: .*This becomes a compile error in the next major release; define reflaxe_ruby_strict_erased_values to make it an error now\./;
if (templateWarning.status !== 0 || !templateWarningText.test(templateWarning.stderr + templateWarning.stdout)) {
  process.stdout.write(templateWarning.stdout);
  process.stderr.write(templateWarning.stderr);
  fail("Expected a template class used as a runtime value to compile with a warning by default.");
}
rmSync(invalidOutputDir, { force: true, recursive: true });
const templateValue = compile(invalidOutputDir, {
  classPath: join(fixtureDir, "invalid_src"),
  main: "InvalidTemplateValueMain",
  defines: ["reflaxe_ruby_strict_erased_values"],
  allowFailure: true,
});
if (templateValue.status === 0) {
  fail("Expected a template class used as a runtime value to fail compilation with reflaxe_ruby_strict_erased_values.");
}
const templateDiagnostic =
  /InvalidTemplateValueMain\.hx:11: characters 40-58 : \[RHX2076\] views\.ErasedTemplateView cannot be used as a runtime value: RailsHx compiles a @:railsTemplate class to an ERB template under app\/views and emits no Ruby constant for it\. For a compile-time reference, pass the class to a typed API such as Template\.of\(views\.ErasedTemplateView\), or declare a typed null local/;
if (/Warning/.test(templateValue.stderr + templateValue.stdout) || !templateDiagnostic.test(templateValue.stderr + templateValue.stdout)) {
  process.stdout.write(templateValue.stdout);
  process.stderr.write(templateValue.stderr);
  fail("The template-value use failed for an unexpected reason.");
}

console.log("[rails-std-support] OK");

function verifyTypeof() {
  const source = join(root, "test", "differential", "type_typeof_values");
  // The interpreter prints nothing when `-cp` points to another directory.
  const oracle = spawnSync("haxe", ["-main", "Main", "--interp"], { cwd: source, encoding: "utf8" });
  if (oracle.status !== 0) {
    process.stderr.write(oracle.stderr);
    fail("The Haxe interpreter could not run test/differential/type_typeof_values.");
  }
  const variants = [
    { name: "native layout", defines: [], std: stdRoot },
    { name: "portable", defines: ["reflaxe_ruby_profile=portable"], std: stdRoot },
    { name: "legacy layout", defines: ["reflaxe_ruby_rails_output_root=app/haxe_gen"], std: "app/haxe_gen/hxruby/haxe_std" },
  ];
  for (const variant of variants) {
    rmSync(typeofOutputDir, { force: true, recursive: true });
    compile(typeofOutputDir, { classPath: source, main: "Main", defines: variant.defines });
    expectStdFiles(`Type.typeof, ${variant.name}`, variant.std, ["type.rb", "value_type.rb"]);
    const ruby = run("ruby", [join(typeofOutputDir, "run.rb")]);
    if (ruby.status !== 0 || ruby.stdout !== oracle.stdout) {
      process.stderr.write(ruby.stderr);
      console.error(`expected: ${JSON.stringify(oracle.stdout)}`);
      console.error(`actual:   ${JSON.stringify(ruby.stdout)}`);
      fail(`Type.typeof in Rails output (${variant.name}) differs from the Haxe interpreter.`);
    }
  }

  rmSync(typeofOutputDir, { force: true, recursive: true });
  compile(typeofOutputDir, { classPath: join(fixtureDir, "typeof_view_src"), main: "Main", includePackages: ["views"] });
  expectStdFiles("Type.typeof in a view", stdRoot, ["type.rb", "value_type.rb"]);
  const render = [
    'require "erb"; require "pathname"',
    "output = Pathname.new(ARGV.fetch(0))",
    "Rails = Module.new",
    "Rails.define_singleton_method(:root) { output }",
    'load output.join("config/initializers/railshx_haxe_std.rb").to_s',
    'view = ERB.new(output.join("app/views/kinds/_kind.html.erb").read)',
    'puts [nil, 2, 1.5].map { |amount| view.result_with_hash(amount: amount)[/<p.*p>/m] }',
  ].join("\n");
  const rendered = run("ruby", ["-e", render, typeofOutputDir]);
  const expectedView = '<p title="TNull">none</p>\n<p title="TInt">whole</p>\n<p title="TFloat">other</p>\n';
  if (rendered.status !== 0 || rendered.stdout !== expectedView) {
    process.stderr.write(rendered.stderr);
    console.error(`actual: ${JSON.stringify(rendered.stdout)}`);
    fail("A view that uses Type.typeof did not render.");
  }

  rmSync(typeofOutputDir, { force: true, recursive: true });
  compile(typeofOutputDir, { classPath: join(fixtureDir, "type_names_src"), main: "Main" });
  expectStdFiles("Type without typeof", stdRoot, ["type.rb"]);
}

function expectStdFiles(label, directory, files) {
  const found = listFiles(join(typeofOutputDir, directory));
  if (JSON.stringify(found) !== JSON.stringify(files)) {
    fail(`${label}: expected the std files ${JSON.stringify(files)} under ${directory}, got ${JSON.stringify(found)}.`);
  }
}

// Std classes with static initializers (haxe_ruby-jlqg.107). Before the fix,
// loading haxe/unserializer.rb raised NameError, because its initializer needs
// a private class whose file loads later. The value must be the same through
// run.rb, through the initializer without Rails, and in a booted application
// with eager loading and with autoloading.
function verifyStaticInitializers() {
  const source = join(fixtureDir, "static_init_src");
  const oracle = spawnSync("haxe", ["-main", "Main", "--interp"], { cwd: source, encoding: "utf8" });
  if (oracle.status !== 0) {
    process.stderr.write(oracle.stderr);
    fail("The Haxe interpreter could not run test/rails_std_support/static_init_src.");
  }
  const variants = [
    { name: "legacy layout", defines: ["reflaxe_ruby_rails_output_root=app/haxe_gen"] },
    { name: "portable", defines: ["reflaxe_ruby_profile=portable"] },
    // Dead code elimination removes the private `Mutex` of haxe.EntryPoint.
    { name: "native layout", defines: [], keep: "haxe.EntryPoint" },
  ];
  for (const variant of variants) {
    rmSync(staticInitOutputDir, { force: true, recursive: true });
    compile(staticInitOutputDir, { classPath: source, main: "Main", defines: variant.defines, keep: variant.keep });
    const ruby = run("ruby", [join(staticInitOutputDir, "run.rb")]);
    if (ruby.status !== 0 || ruby.stdout !== oracle.stdout) {
      process.stderr.write(ruby.stderr);
      console.error(`expected: ${JSON.stringify(oracle.stdout)}`);
      console.error(`actual:   ${JSON.stringify(ruby.stdout)}`);
      fail(`Std classes with static initializers in Rails output (${variant.name}) differ from the Haxe interpreter.`);
    }
  }
  // `Xml` and `DateTools` are Haxe std classes without a package. They are not
  // files of the application, although Zeitwerk could load them.
  const generated = readdirSync(join(staticInitOutputDir, "app", "lib", "railshx", "generated"));
  if (["xml", "xml.rb", "date_tools.rb"].some((file) => generated.includes(file))) {
    fail(`A Haxe std class is among the classes of the application: ${generated.join(", ")}.`);
  }
  const initializer = readFileSync(join(staticInitOutputDir, "config", "initializers", "railshx_haxe_std.rb"), "utf8");
  if (!initializer.endsWith("# These static initializers need more than one of the files above.\nHaxe::EntryPoint.__hx_static_init\nHaxe::Unserializer.__hx_static_init\n")) {
    fail(`The initializer must run the static initializers that wait for other files, after the last file:\n${initializer}`);
  }
  const stubbed = run("ruby", [join(fixtureDir, "verify_static_init.rb"), staticInitOutputDir]);
  if (stubbed.status !== 0 || stubbed.stdout !== oracle.stdout) {
    process.stdout.write(stubbed.stdout);
    process.stderr.write(stubbed.stderr);
    fail("The generated initializer did not load the std classes with static initializers.");
  }
  for (const mode of ["eager", "autoload"]) {
    verifyWithRails(staticInitOutputDir, [mode], "verify_static_init.rb", oracle.stdout);
  }
}

// A mailer preview, a Haxe-authored test, and a class that catches a Haxe value
// name the hxruby runtime and do not require it. Before the fix each of them
// raised NameError in an application that had loaded no other generated class.
// Every kind runs in its own process, with eager loading and with autoloading.
function verifyRuntimeReach() {
  rmSync(runtimeReachOutputDir, { force: true, recursive: true });
  compile(runtimeReachOutputDir, {
    classPath: join(fixtureDir, "runtime_reach_src"),
    main: "Main",
    includePackages: ["previews", "test_haxe"],
  });
  const initializer = join(runtimeReachOutputDir, "config", "initializers", "railshx_haxe_std.rb");
  const unreachable = unreachableRuntimeUses(runtimeReachOutputDir);
  if (unreachable.length > 0) {
    fail(`Generated files use the hxruby runtime, and nothing loads it first:\n${unreachable.join("\n")}`);
  }
  const kinds = { preview: "note null 1.5-2 [1.5,2]\n", test: "passed\n", exception: "no\nClass cast error\n", enum: "n\n" };
  for (const mode of ["eager", "autoload"]) {
    for (const [kind, output] of Object.entries(kinds)) {
      verifyWithRails(runtimeReachOutputDir, [mode, kind], "verify_runtime_reach.rb", output);
    }
  }
  // The check itself must see each file when the initializer is absent.
  rmSync(initializer);
  const found = unreachableRuntimeUses(runtimeReachOutputDir).map((line) => line.split(" ")[0]);
  const wanted = [
    "app/lib/railshx/generated/services/kind_text.rb",
    "test/generated/note_text_haxe_test.rb",
    "test/mailers/previews/note_mailer_preview.rb",
  ];
  if (JSON.stringify(found) !== JSON.stringify(wanted)) {
    fail(`The runtime check must report ${JSON.stringify(wanted)} without the initializer, got ${JSON.stringify(found)}.`);
  }
}

// Rails mode writes no class under `rails.*`. A use that leaves such a constant
// in the Ruby text fails when it runs, so it gets a warning at the Haxe
// position, or an error with -D reflaxe_ruby_strict_erased_values. A use that
// works gets neither.
function verifyDroppedFacades() {
  const source = { classPath: join(fixtureDir, "dropped_facade_src"), main: "Main", allowFailure: true };
  rmSync(droppedFacadeOutputDir, { force: true, recursive: true });
  const warned = compile(droppedFacadeOutputDir, source);
  const text = warned.stdout + warned.stderr;
  const found = [...text.matchAll(/Main\.hx:(\d+): characters [\d-]+ : Warning : (\S+) has no Ruby class when the application runs, but \S+ names it as `([\w:]+)`/g)]
    .map((match) => match.slice(1).join(" "));
  const wanted = [
    "12 rails.tools.Helper Rails::Tools::Helper",
    "16 rails.tools.Helper Rails::Tools::Helper",
    "20 rails.turbo.StreamName Rails::Turbo::StreamName::StreamNameImpl",
  ];
  if (warned.status !== 0 || JSON.stringify(found) !== JSON.stringify(wanted) || text.match(/Warning/g).length !== wanted.length) {
    process.stdout.write(text);
    fail("Expected one warning for each use of a class under `rails.*` that has no Ruby constant.");
  }
  const ruby = run("ruby", [join(droppedFacadeOutputDir, "run.rb")]);
  if (ruby.status !== 0 || ruby.stdout !== "todos\nsigned\n") {
    process.stderr.write(ruby.stderr);
    fail("The facade calls that got no warning must run.");
  }
  rmSync(droppedFacadeOutputDir, { force: true, recursive: true });
  const strict = compile(droppedFacadeOutputDir, { ...source, defines: ["reflaxe_ruby_strict_erased_values"] });
  if (strict.status === 0 || !/Main\.hx:12: characters [\d-]+ : rails\.tools\.Helper has no Ruby class/.test(strict.stderr + strict.stdout)) {
    process.stdout.write(strict.stdout + strict.stderr);
    fail("Expected reflaxe_ruby_strict_erased_values to reject a class under `rails.*` without a Ruby constant.");
  }
}

function verifyWithRails(appDir, modes, script = "verify.rb", expectedOutput = null) {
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
  const boot = run("bundle", ["exec", "ruby", join(fixtureDir, script), appDir, "--rails", ...modes], { env });
  if (expectedOutput === null) {
    process.stdout.write(boot.stdout);
  }
  if (boot.status !== 0 || (expectedOutput !== null && boot.stdout !== expectedOutput)) {
    process.stdout.write(boot.stdout);
    process.stderr.write(boot.stderr);
    fail(`A Rails application (${script} ${modes.join(" ")}) could not use the generated std types.`);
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
  for (const define of options.defines ?? []) {
    args.push("-D", define);
  }
  for (const includePackage of options.includePackages ?? []) {
    args.push("--macro", `include("${includePackage}")`);
  }
  if (options.keep) {
    args.push("--macro", `keep("${options.keep}")`);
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

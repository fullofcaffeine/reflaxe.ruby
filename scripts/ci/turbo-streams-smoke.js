#!/usr/bin/env node

const { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { writeRailsHostFiles, writeRuntimeFile } = require("./lib/rails-host-app");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./lib/rails-test-evidence");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "turbo_streams");
const runtimeAppDir = join(root, "test", ".generated", "turbo_streams_runtime");
const modelsAppDir = join(root, "test", ".generated", "turbo_streams_models");
const invalidSourceDir = join(root, "test", ".generated", "turbo_streams_invalid_src");
const invalidOutputDir = join(root, "test", ".generated", "turbo_streams_invalid_out");
const templateOfSourceDir = join(root, "test", ".generated", "turbo_streams_template_of_src");
const templateOfOutputDir = join(root, "test", ".generated", "turbo_streams_template_of_out");
const invalidStringTargetSourceDir = join(root, "test", ".generated", "turbo_streams_invalid_string_target_src");
const invalidStringTargetOutputDir = join(root, "test", ".generated", "turbo_streams_invalid_string_target_out");
const invalidRefreshStreamSourceDir = join(root, "test", ".generated", "turbo_streams_invalid_refresh_stream_src");
const invalidRefreshStreamOutputDir = join(root, "test", ".generated", "turbo_streams_invalid_refresh_stream_out");
const invalidRefreshRequestSourceDir = join(root, "test", ".generated", "turbo_streams_invalid_refresh_request_src");
const invalidRefreshRequestOutputDir = join(root, "test", ".generated", "turbo_streams_invalid_refresh_request_out");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
const railsVersion = supportMatrix.railsHx.verifiedRuntime.railsVersion;
// This focused fixture pins the exact upstream version whose refresh API shape
// and runtime bytes own the stable contract; public generated apps remain >=2.0.
const turboRailsVersion = "2.0.23";

rmSync(outputDir, { force: true, recursive: true });
rmSync(runtimeAppDir, { force: true, recursive: true });
rmSync(modelsAppDir, { force: true, recursive: true });
rmSync(invalidSourceDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });
rmSync(invalidStringTargetSourceDir, { force: true, recursive: true });
rmSync(invalidStringTargetOutputDir, { force: true, recursive: true });
rmSync(invalidRefreshStreamSourceDir, { force: true, recursive: true });
rmSync(invalidRefreshStreamOutputDir, { force: true, recursive: true });
rmSync(invalidRefreshRequestSourceDir, { force: true, recursive: true });
rmSync(invalidRefreshRequestOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source for Turbo Streams smoke.");
}

compileTurboStreams(outputDir);

// Generated stream helper Ruby and ERB partial shape is covered by committed
// snapshots. This smoke keeps the non-snapshot checks: required files, Ruby
// syntax, and negative typing diagnostics for locals and stream targets.
for (const file of [
  "app/lib/railshx/generated/main.rb",
  "app/views/todos/_todo.html.erb",
  "run.rb",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    fail(`Expected Turbo Streams output file missing: ${fullPath}`);
  }
}

for (const file of ["app/lib/railshx/generated/main.rb", "run.rb"]) {
  const result = run("ruby", ["-c", join(outputDir, file)], { allowFailure: true });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
}

const mainRuby = readFileSync(join(outputDir, "app", "lib", "railshx", "generated", "main.rb"), "utf8");
for (const expected of [
  /def self\.refresh_tag\(\)/,
  /turbo_stream\.refresh\(\)/,
  /def self\.refresh_tag_for_request\(\)/,
  /turbo_stream\.refresh\(request_id: "request-123"\)/,
  /def self\.refresh_tag_with_display_options\(\)/,
  /turbo_stream\.refresh\(method: "morph", scroll: "preserve"\)/,
  /def self\.broadcast_refresh\(\)/,
  /Turbo::StreamsChannel\.broadcast_refresh_to\("todos"\)/,
  /def self\.broadcast_refresh_for_request\(\)/,
  /Turbo::StreamsChannel\.broadcast_refresh_to\("todos", request_id: "request-123"\)/,
  /def self\.broadcast_refresh_with_options\(\)/,
  /Turbo::StreamsChannel\.broadcast_refresh_to\("todos", request_id: "request-123", method: "morph", scroll: "preserve"\)/,
  /def self\.broadcast_refresh_later\(\)/,
  /Turbo::StreamsChannel\.broadcast_refresh_later_to\("todos"\)/,
  /def self\.broadcast_refresh_later_with_options\(\)/,
  /Turbo::StreamsChannel\.broadcast_refresh_later_to\("todos", request_id: "request-123", method: "morph", scroll: "preserve"\)/,
  /Turbo::StreamsChannel\.broadcast_append_later_to\("todos", target: "todos", partial: "todos\/todo", locals:/,
  /Turbo::StreamsChannel\.broadcast_prepend_later_to\("todos", target: "todos", partial: "todos\/todo", locals:/,
  /Turbo::StreamsChannel\.broadcast_before_later_to\("todos", target: "todos", partial: "todos\/todo", locals:/,
  /Turbo::StreamsChannel\.broadcast_after_later_to\("todos", target: "todos", partial: "todos\/todo", locals:/,
  /Turbo::StreamsChannel\.broadcast_replace_later_to\("todos", target: "todos", partial: "todos\/todo", locals:/,
  /Turbo::StreamsChannel\.broadcast_update_later_to\("todos", target: "todos", partial: "todos\/todo", locals:/,
]) {
  if (!expected.test(mainRuby)) {
    fail(`Typed Turbo Streams output missing expected structural call: ${expected}`);
  }
}

writeInvalidFixtures();

const invalidLocals = compileTurboStreams(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidLocalsMain",
  allowFailure: true,
});
if (invalidLocals.status === 0) {
  fail("Expected invalid Turbo Streams locals compile to fail.");
}
if (!/has no field completed|completed|Bool/.test(invalidLocals.stderr + invalidLocals.stdout)) {
  process.stdout.write(invalidLocals.stdout);
  process.stderr.write(invalidLocals.stderr);
  fail("Invalid Turbo Streams locals failed for an unexpected reason.");
}

const invalidTarget = compileTurboStreams(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidTargetMain",
  allowFailure: true,
});
if (invalidTarget.status === 0) {
  fail("Expected invalid Turbo Streams target compile to fail.");
}
if (!/Int should be rails\.turbo\.StreamTarget|StreamTarget|Cannot unify/.test(invalidTarget.stderr + invalidTarget.stdout)) {
  process.stdout.write(invalidTarget.stdout);
  process.stderr.write(invalidTarget.stderr);
  fail("Invalid Turbo Streams target failed for an unexpected reason.");
}

// Haxe lets a `Dynamic` value through any locals type. Rails then gets the value
// as it is, with no conversion of its names.
writeFileSync(join(invalidSourceDir, "DynamicLocalsMain.hx"), `import rails.action_view.Template;
import rails.turbo.StreamTarget;
import rails.turbo.TurboStreams;
import views.TodoRowView;

class DynamicLocalsMain {
	static function main() {
		var dynamicLocals:Dynamic = {domId: "todo_1"};
		TurboStreams.prepend(StreamTarget.named("todos"), Template.of(TodoRowView), dynamicLocals);
	}
}
`);
compileTurboStreams(invalidOutputDir, { classPath: invalidSourceDir, main: "DynamicLocalsMain" });
if (!readFileSync(join(invalidOutputDir, "app", "lib", "railshx", "generated", "dynamic_locals_main.rb"), "utf8")
  .includes('turbo_stream.prepend("todos", partial: "todos/todo", locals: dynamic_locals)')) {
  fail("A Dynamic locals value must reach the render as it is.");
}

const invalidDelayedLocals = compileTurboStreams(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidDelayedLocalsMain",
  allowFailure: true,
});
if (invalidDelayedLocals.status === 0) {
  fail("Expected invalid delayed Turbo Streams locals compile to fail.");
}
if (!/has no field completed|completed|Bool/.test(invalidDelayedLocals.stderr + invalidDelayedLocals.stdout)) {
  process.stdout.write(invalidDelayedLocals.stdout);
  process.stderr.write(invalidDelayedLocals.stderr);
  fail("Invalid delayed Turbo Streams locals failed for an unexpected reason.");
}

const invalidDelayedStream = compileTurboStreams(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidDelayedStreamMain",
  allowFailure: true,
});
if (invalidDelayedStream.status === 0) {
  fail("Expected delayed Turbo render broadcast to reject a raw String stream name.");
}
if (!/String should be rails\.turbo\.StreamName|StreamName|Cannot unify/.test(invalidDelayedStream.stderr + invalidDelayedStream.stdout)) {
  process.stdout.write(invalidDelayedStream.stdout);
  process.stderr.write(invalidDelayedStream.stderr);
  fail("Invalid delayed Turbo render stream failed for an unexpected reason.");
}

const invalidDelayedTarget = compileTurboStreams(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidDelayedTargetMain",
  allowFailure: true,
});
if (invalidDelayedTarget.status === 0) {
  fail("Expected delayed Turbo render broadcast to reject a raw String target.");
}
if (!/String should be rails\.turbo\.StreamTarget|StreamTarget|Cannot unify/.test(invalidDelayedTarget.stderr + invalidDelayedTarget.stdout)) {
  process.stdout.write(invalidDelayedTarget.stdout);
  process.stderr.write(invalidDelayedTarget.stderr);
  fail("Invalid delayed Turbo render target failed for an unexpected reason.");
}

const invalidDelayedTemplate = compileTurboStreams(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidDelayedTemplateMain",
  allowFailure: true,
});
if (invalidDelayedTemplate.status === 0) {
  fail("Expected delayed Turbo render broadcast to reject a raw String template.");
}
if (!/String should be rails\.action_view\.Template|Template|Cannot unify/.test(invalidDelayedTemplate.stderr + invalidDelayedTemplate.stdout)) {
  process.stdout.write(invalidDelayedTemplate.stdout);
  process.stderr.write(invalidDelayedTemplate.stderr);
  fail("Invalid delayed Turbo render template failed for an unexpected reason.");
}

// A stream action is an opaque TurboStream (haxe_ruby-fj0j.8). turbo-rails
// returns a String subclass, and earlier releases typed the action as
// Dynamic, so using it as a String stays legal in major 1 with a deprecation
// warning; -D reflaxe_ruby_strict_turbo_streams makes it an error. A String
// used as an action never compiled through a typed TurboStream, so it is
// always an error.
const actionAsString = compileTurboStreams(invalidOutputDir, { classPath: invalidSourceDir, main: "InvalidActionAsStringMain", allowFailure: true });
if (actionAsString.status !== 0
  || !/InvalidActionAsStringMain\.hx:\d+: .*Warning : \(WDeprecated\) A TurboStream action is not a String/.test(actionAsString.stderr + actionAsString.stdout)) {
  process.stdout.write(actionAsString.stdout);
  process.stderr.write(actionAsString.stderr);
  fail("A stream action used as a String should still compile, with a deprecation warning.");
}
const actionAsStringRuby = readFileSync(join(invalidOutputDir, "app", "lib", "railshx", "generated", "invalid_action_as_string_main.rb"), "utf8");
if (!actionAsStringRuby.includes('markup = turbo_stream.remove("todos")')) {
  process.stdout.write(actionAsStringRuby);
  fail("The deprecated TurboStream-to-String conversion should leave the plain turbo_stream call.");
}
for (const negative of [
  {
    main: "InvalidActionAsStringMain",
    defines: ["reflaxe_ruby_strict_turbo_streams"],
    pattern: /rails\.turbo\.TurboStream should be String/,
  },
  { main: "InvalidStringAsActionMain", defines: [], pattern: /String should be rails\.turbo\.TurboStream/ },
]) {
  const result = compileTurboStreams(invalidOutputDir, { classPath: invalidSourceDir, main: negative.main, defines: negative.defines, allowFailure: true });
  if (result.status === 0 || !negative.pattern.test(result.stderr + result.stdout)) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`${negative.main} should fail with ${negative.pattern}.`);
  }
}

// `Template.of(ViewClass)` reads `Template<TLocals>` from the view's
// `@:railsTemplateAst` method. A snapshot cannot own these checks: the positive
// case proves that an un-ascribed call type-checks its locals and still emits
// the same Rails call, and the negative cases prove the compile diagnostics.
writeTemplateOfFixtures();

compileTurboStreams(templateOfOutputDir, { classPath: templateOfSourceDir, main: "InferredLocalsMain" });
const inferredRuby = readFileSync(join(templateOfOutputDir, "app", "lib", "railshx", "generated", "inferred_locals_main.rb"), "utf8");
for (const expected of [
  'turbo_stream.append(target, partial: "todos/todo", locals: {dom_id: "todo_1", title: "inferred", completed: false})',
  'turbo_stream.replace(target, partial: "todos/todo", locals: {dom_id: "todo_1", title: "same shape", completed: true})',
  'turbo_stream.update(target, partial: "todos/count", locals: {count: 2})',
  'turbo_stream.update(target, partial: "todos/count", locals: {count: 2, note: "optional"})',
  'turbo_stream.update(target, partial: "todos/empty", locals: {})',
]) {
  if (!inferredRuby.includes(expected)) {
    process.stdout.write(inferredRuby);
    fail(`Template.of inferred-locals output is missing: ${expected}`);
  }
}

for (const negative of [
  {
    main: "WrongAscriptionMain",
    why: "an ascription to another view's locals",
    pattern: /WrongAscriptionMain\.hx:\d+: .*Template\.of\(TodoRowView\) is Template<views\.TodoRowLocals>, not Template<views\.BadgeLocals>/,
  },
  {
    main: "SubsetAscriptionMain",
    why: "an ascription that omits required locals",
    pattern: /SubsetAscriptionMain\.hx:\d+: .*Template\.of\(TodoRowView\) is Template<views\.TodoRowLocals>, not Template<\{ domId : String \}>/,
  },
  {
    main: "WrongLocalsMain",
    why: "wrong locals without an ascription",
    pattern: /WrongLocalsMain\.hx:\d+: .*Object requires fields: (?:title|domId|completed)/,
  },
  {
    main: "NoLocalsAscriptionMain",
    why: "locals for a view that reads none",
    pattern: /NoLocalsAscriptionMain\.hx:\d+: .*Template\.of\(EmptyView\) is Template<\{ \}>, not Template<views\.BadgeLocals>/,
  },
]) {
  const result = compileTurboStreams(templateOfOutputDir, { classPath: templateOfSourceDir, main: negative.main, allowFailure: true });
  if (result.status === 0) {
    fail(`Expected Template.of to reject ${negative.why}.`);
  }
  if (!negative.pattern.test(result.stderr + result.stdout)) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`Template.of rejected ${negative.why} for an unexpected reason.`);
  }
}

writeInvalidStringTargetFixture();

const invalidStringTarget = compileTurboStreams(invalidStringTargetOutputDir, {
  classPath: invalidStringTargetSourceDir,
  main: "InvalidStringTargetMain",
  allowFailure: true,
});
if (invalidStringTarget.status === 0) {
  fail("Expected invalid Turbo Streams raw string target compile to fail.");
}
if (!/String should be rails\.turbo\.StreamTarget|StreamTarget|Cannot unify/.test(invalidStringTarget.stderr + invalidStringTarget.stdout)) {
  process.stdout.write(invalidStringTarget.stdout);
  process.stderr.write(invalidStringTarget.stderr);
  fail("Invalid Turbo Streams raw string target failed for an unexpected reason.");
}

writeInvalidRefreshStreamFixture();

const invalidRefreshStream = compileTurboStreams(invalidRefreshStreamOutputDir, {
  classPath: invalidRefreshStreamSourceDir,
  main: "InvalidRefreshStreamMain",
  allowFailure: true,
});
if (invalidRefreshStream.status === 0) {
  fail("Expected Turbo refresh broadcast to reject a raw String stream name.");
}
if (!/String should be rails\.turbo\.StreamName|StreamName|Cannot unify/.test(invalidRefreshStream.stderr + invalidRefreshStream.stdout)) {
  process.stdout.write(invalidRefreshStream.stdout);
  process.stderr.write(invalidRefreshStream.stderr);
  fail("Invalid Turbo refresh stream failed for an unexpected reason.");
}

writeInvalidRefreshRequestFixture();

const invalidRefreshRequest = compileTurboStreams(invalidRefreshRequestOutputDir, {
  classPath: invalidRefreshRequestSourceDir,
  main: "InvalidRefreshRequestMain",
  allowFailure: true,
});
if (invalidRefreshRequest.status === 0) {
  fail("Expected Turbo refresh to reject a raw String request ID.");
}
if (!/String should be (?:Null<)?rails\.turbo\.(?:TurboRequestId|TurboRefreshOptions)|TurboRequestId|TurboRefreshOptions|Cannot unify/.test(invalidRefreshRequest.stderr + invalidRefreshRequest.stdout)) {
  process.stdout.write(invalidRefreshRequest.stdout);
  process.stderr.write(invalidRefreshRequest.stderr);
  fail("Invalid Turbo refresh request ID failed for an unexpected reason.");
}

const invalidRefreshMethod = compileTurboStreams(invalidRefreshRequestOutputDir, {
  classPath: invalidRefreshRequestSourceDir,
  main: "InvalidRefreshMethodMain",
  allowFailure: true,
});
if (invalidRefreshMethod.status === 0) {
  fail("Expected Turbo refresh to reject a raw String method.");
}
if (!/String should be rails\.turbo\.TurboRefreshMethod|TurboRefreshMethod|Cannot unify/.test(invalidRefreshMethod.stderr + invalidRefreshMethod.stdout)) {
  process.stdout.write(invalidRefreshMethod.stdout);
  process.stderr.write(invalidRefreshMethod.stderr);
  fail("Invalid Turbo refresh method failed for an unexpected reason.");
}

const invalidRefreshScroll = compileTurboStreams(invalidRefreshRequestOutputDir, {
  classPath: invalidRefreshRequestSourceDir,
  main: "InvalidRefreshScrollMain",
  allowFailure: true,
});
if (invalidRefreshScroll.status === 0) {
  fail("Expected Turbo refresh to reject a raw String scroll strategy.");
}
if (!/String should be rails\.turbo\.TurboRefreshScroll|TurboRefreshScroll|Cannot unify/.test(invalidRefreshScroll.stderr + invalidRefreshScroll.stdout)) {
  process.stdout.write(invalidRefreshScroll.stdout);
  process.stderr.write(invalidRefreshScroll.stderr);
  fail("Invalid Turbo refresh scroll strategy failed for an unexpected reason.");
}

const invalidRefreshField = compileTurboStreams(invalidRefreshRequestOutputDir, {
  classPath: invalidRefreshRequestSourceDir,
  main: "InvalidRefreshFieldMain",
  allowFailure: true,
});
if (invalidRefreshField.status === 0) {
  fail("Expected Turbo refresh to reject an unknown option field.");
}
if (!/options must be a typed object literal|bogus|TurboRefreshOptions/.test(invalidRefreshField.stderr + invalidRefreshField.stdout)) {
  process.stdout.write(invalidRefreshField.stdout);
  process.stderr.write(invalidRefreshField.stderr);
  fail("Invalid Turbo refresh option field failed for an unexpected reason.");
}

const invalidRefreshLaterField = compileTurboStreams(invalidRefreshRequestOutputDir, {
  classPath: invalidRefreshRequestSourceDir,
  main: "InvalidRefreshLaterFieldMain",
  allowFailure: true,
});
if (invalidRefreshLaterField.status === 0) {
  fail("Expected delayed Turbo refresh to reject an unknown option field.");
}
if (!/options must be a typed object literal|bogus|TurboRefreshOptions/.test(invalidRefreshLaterField.stderr + invalidRefreshLaterField.stdout)) {
  process.stdout.write(invalidRefreshLaterField.stdout);
  process.stderr.write(invalidRefreshLaterField.stderr);
  fail("Invalid delayed Turbo refresh option field failed for an unexpected reason.");
}

materializeRuntimeRailsApp();

const bundleProbe = run("bundle", ["check"], {
  cwd: runtimeAppDir,
  allowFailure: true,
});
if (bundleProbe.status !== 0) {
  if (requireRails) {
    assertRuntimeRubySupportsRails();
    process.stdout.write("[turbo-streams] Rails/Turbo bundle missing; running bundle install because REQUIRE_RAILS=1.\n");
    run("bundle", ["install"], { cwd: runtimeAppDir });
  } else {
    process.stdout.write("[turbo-streams] Rails/Turbo bundle unavailable; skipped refresh runtime test pass.\n");
    process.stdout.write("[turbo-streams] Set REQUIRE_RAILS=1 to install verified gems and make this lane mandatory.\n");
    console.log("[turbo-streams] OK");
    process.exit(0);
  }
}

// `-v` prints one line for each test. The lane requires a passing line for
// every test of the app, because an exit status of 0 does not prove that
// Rails ran them (see lib/rails-test-evidence.js).
const railsTests = run("bundle", ["exec", "rails", "test", "-v"], {
  cwd: runtimeAppDir,
  allowFailure: true,
  env: { ...process.env, RAILS_ENV: "test" },
});
requireRailsRanTests({ label: "turbo-streams", appDir: runtimeAppDir, output: `${railsTests.stdout}${railsTests.stderr}` });
console.log("[turbo-streams] Rails refresh and delayed render broadcast runtime OK");

runModelBroadcasts();
console.log("[turbo-streams] Model broadcasts reach the streams of the page OK");

console.log("[turbo-streams] OK");

function compileTurboStreams(targetDir, options = {}) {
  const args = [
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
    options.classPath ?? join(root, "examples", "turbo_streams"),
    // The last class path wins, so a program with its own Main leaves the example out.
    ...(options.withExample === false ? [] : ["-cp", join(root, "examples", "turbo_streams")]),
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    options.main ?? "Main",
  ];
  return run("haxe", args, { allowFailure: options.allowFailure });
}

function writeInvalidFixtures() {
  mkdirSync(invalidSourceDir, { recursive: true });
  // A stream action is an opaque TurboStream (haxe_ruby-fj0j.8): text is not
  // a server-rendered stream action, and using an action as text is deprecated.
  writeFileSync(join(invalidSourceDir, "InvalidActionAsStringMain.hx"), [
    "import rails.turbo.StreamTarget;",
    "import rails.turbo.TurboStreams;",
    "class InvalidActionAsStringMain {",
    "\tstatic function main():Void {",
    "\t\tvar markup:String = TurboStreams.remove(StreamTarget.named(\"todos\"));",
    "\t\tSys.println(markup);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidStringAsActionMain.hx"), [
    "import rails.turbo.TurboStream;",
    "class InvalidStringAsActionMain {",
    "\tstatic function main():Void {",
    "\t\tvar action:TurboStream = \"<turbo-stream action=\\\"remove\\\" target=\\\"todos\\\"></turbo-stream>\";",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidLocalsMain.hx"), [
    "import rails.action_view.Template;",
    "import rails.turbo.StreamTarget;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView;",
    "class InvalidLocalsMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.append(StreamTarget.named(\"todos\"), Template.of(TodoRowView), {domId: \"todo_1\", title: \"missing completion\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidTargetMain.hx"), [
    "import rails.action_view.Template;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView;",
    "import views.TodoRowView.TodoRowLocals;",
    "class InvalidTargetMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.remove(42);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidDelayedLocalsMain.hx"), [
    "import rails.action_view.Template;",
    "import rails.turbo.StreamName;",
    "import rails.turbo.StreamTarget;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView;",
    "class InvalidDelayedLocalsMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.broadcastAppendLaterTo(StreamName.named(\"todos\"), StreamTarget.named(\"todos\"), Template.of(TodoRowView), {domId: \"todo_1\", title: \"missing completion\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidDelayedStreamMain.hx"), [
    "import rails.action_view.Template;",
    "import rails.turbo.StreamTarget;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView;",
    "import views.TodoRowView.TodoRowLocals;",
    "class InvalidDelayedStreamMain {",
    "\tstatic function main():Void {",
    "\t\tvar locals:TodoRowLocals = {domId: \"todo_1\", title: \"typed\", completed: false};",
    "\t\tTurboStreams.broadcastAppendLaterTo(\"todos\", StreamTarget.named(\"todos\"), Template.of(TodoRowView), locals);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidDelayedTargetMain.hx"), [
    "import rails.action_view.Template;",
    "import rails.turbo.StreamName;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView;",
    "import views.TodoRowView.TodoRowLocals;",
    "class InvalidDelayedTargetMain {",
    "\tstatic function main():Void {",
    "\t\tvar locals:TodoRowLocals = {domId: \"todo_1\", title: \"typed\", completed: false};",
    "\t\tTurboStreams.broadcastAppendLaterTo(StreamName.named(\"todos\"), \"todos\", Template.of(TodoRowView), locals);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidDelayedTemplateMain.hx"), [
    "import rails.turbo.StreamName;",
    "import rails.turbo.StreamTarget;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView.TodoRowLocals;",
    "class InvalidDelayedTemplateMain {",
    "\tstatic function main():Void {",
    "\t\tvar locals:TodoRowLocals = {domId: \"todo_1\", title: \"typed\", completed: false};",
    "\t\tTurboStreams.broadcastAppendLaterTo(StreamName.named(\"todos\"), StreamTarget.named(\"todos\"), \"todos/todo\", locals);",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function writeTemplateOfFixtures() {
  rmSync(templateOfSourceDir, { recursive: true, force: true });
  mkdirSync(join(templateOfSourceDir, "views"), { recursive: true });
  const view = (name, path, signature, extra = []) => writeFileSync(join(templateOfSourceDir, "views", `${name}.hx`), [
    "package views;",
    "",
    "import rails.action_view.HtmlNode;",
    "",
    ...extra,
    `@:railsTemplate("${path}")`,
    "@:railsTemplateAst(\"render\")",
    `class ${name} {`,
    `\tpublic static function render(${signature}):HtmlNode {`,
    "\t\treturn <span>row</span>;",
    "\t}",
    "}",
    "",
  ].join("\n"));
  // A `locals` object, one parameter for each Rails local, and no locals.
  view("BadgeView", "todos/_badge", "locals:BadgeLocals", ["typedef BadgeLocals = {", "\tvar label:String;", "}", ""]);
  view("CountView", "todos/_count", "count:Int, ?note:String");
  view("EmptyView", "todos/_empty", "");
  const main = (name, body) => writeFileSync(join(templateOfSourceDir, `${name}.hx`), [
    "import rails.action_view.Template;",
    "import rails.turbo.StreamTarget;",
    "import rails.turbo.TurboStreams;",
    "import views.BadgeView;",
    "import views.BadgeView.BadgeLocals;",
    "import views.CountView;",
    "import views.EmptyView;",
    "import views.TodoRowView;",
    "",
    "typedef SameShapeLocals = {",
    "\tvar domId:String;",
    "\tvar title:String;",
    "\tvar completed:Bool;",
    "}",
    "",
    `class ${name} {`,
    "\tstatic function main():Void {",
    "\t\tvar target = StreamTarget.named(\"todos\");",
    ...body.map((line) => `\t\t${line}`),
    "\t}",
    "}",
    "",
  ].join("\n"));
  main("InferredLocalsMain", [
    "TurboStreams.append(target, Template.of(TodoRowView), {domId: \"todo_1\", title: \"inferred\", completed: false});",
    "TurboStreams.replace(target, (Template.of(TodoRowView) : Template<SameShapeLocals>), {domId: \"todo_1\", title: \"same shape\", completed: true});",
    "TurboStreams.update(target, Template.of(CountView), {count: 2});",
    "TurboStreams.update(target, Template.of(CountView), {count: 2, note: \"optional\"});",
    "TurboStreams.update(target, Template.of(EmptyView), {});",
  ]);
  main("WrongAscriptionMain", ["TurboStreams.replace(target, (Template.of(TodoRowView) : Template<BadgeLocals>), {label: \"x\"});"]);
  main("SubsetAscriptionMain", ["TurboStreams.replace(target, (Template.of(TodoRowView) : Template<{domId:String}>), {domId: \"todo_1\"});"]);
  main("WrongLocalsMain", ["TurboStreams.replace(target, Template.of(TodoRowView), {label: \"x\"});"]);
  main("NoLocalsAscriptionMain", ["TurboStreams.replace(target, (Template.of(EmptyView) : Template<BadgeLocals>), {label: \"x\"});"]);
}

function writeInvalidStringTargetFixture() {
  mkdirSync(invalidStringTargetSourceDir, { recursive: true });
  writeFileSync(join(invalidStringTargetSourceDir, "InvalidStringTargetMain.hx"), [
    "import rails.action_view.Template;",
    "import rails.turbo.TurboStreams;",
    "import views.TodoRowView;",
    "import views.TodoRowView.TodoRowLocals;",
    "class InvalidStringTargetMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.remove(\"todos\");",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function writeInvalidRefreshStreamFixture() {
  mkdirSync(invalidRefreshStreamSourceDir, { recursive: true });
  writeFileSync(join(invalidRefreshStreamSourceDir, "InvalidRefreshStreamMain.hx"), [
    "import rails.turbo.TurboStreams;",
    "class InvalidRefreshStreamMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.broadcastRefreshLaterTo(\"todos\");",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function writeInvalidRefreshRequestFixture() {
  mkdirSync(invalidRefreshRequestSourceDir, { recursive: true });
  writeFileSync(join(invalidRefreshRequestSourceDir, "InvalidRefreshRequestMain.hx"), [
    "import rails.turbo.TurboStreams;",
    "class InvalidRefreshRequestMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.refresh(\"request-123\");",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidRefreshRequestSourceDir, "InvalidRefreshMethodMain.hx"), [
    "import rails.turbo.TurboStreams;",
    "class InvalidRefreshMethodMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.refresh({method: \"morph\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidRefreshRequestSourceDir, "InvalidRefreshScrollMain.hx"), [
    "import rails.turbo.TurboStreams;",
    "class InvalidRefreshScrollMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.refresh({scroll: \"preserve\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidRefreshRequestSourceDir, "InvalidRefreshFieldMain.hx"), [
    "import rails.turbo.TurboStreams;",
    "class InvalidRefreshFieldMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.refresh({bogus: true});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidRefreshRequestSourceDir, "InvalidRefreshLaterFieldMain.hx"), [
    "import rails.turbo.StreamName;",
    "import rails.turbo.TurboStreams;",
    "class InvalidRefreshLaterFieldMain {",
    "\tstatic function main():Void {",
    "\t\tTurboStreams.broadcastRefreshLaterTo(StreamName.named(\"todos\"), {bogus: true});",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function materializeRuntimeRailsApp() {
  mkdirSync(runtimeAppDir, { recursive: true });
  copyFile(
    join(outputDir, "app", "lib", "railshx", "generated", "main.rb"),
    "app/lib/railshx/generated/main.rb",
  );
  copyFile(
    join(outputDir, "app", "views", "todos", "_todo.html.erb"),
    "app/views/todos/_todo.html.erb",
  );

  // `bundle exec rails ...` finds the app through bin/rails. Without it the
  // command prints the `rails new` usage text, exits with 0, and does nothing.
  writeRailsCommandFiles(runtimeAppDir);

  writeFile("Gemfile", `source "https://rubygems.org"

gem "rails", "${railsVersion}"
gem "turbo-rails", "${turboRailsVersion}"
`);

  writeFile("config/application.rb", `require "rails"
require "action_controller/railtie"
require "action_view/railtie"
require "active_job/railtie"
require "action_cable/engine"
require "turbo-rails"

module HXRubyTurboStreams
  class Application < Rails::Application
    config.load_defaults 8.1
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
  end
end
`);

  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  // The adapter that Rails writes for the test environment. The broadcast
  // assertions (ActionCable::TestHelper) read it.
  writeFile("config/cable.yml", `test:
  adapter: test
`);

  // Turbo renders broadcast partials through ApplicationController.
  writeFile("app/controllers/application_controller.rb", `class ApplicationController < ActionController::Base
end
`);

  writeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "action_cable/test_helper"
require "active_job/test_helper"
`);

  writeFile("test/turbo_refresh_test.rb", `require "test_helper"
require Rails.root.join("app/lib/railshx/generated/main")

class TurboRefreshTest < ActiveSupport::TestCase
  include ActionCable::TestHelper
  include ActiveJob::TestHelper

  setup do
    clear_enqueued_jobs
    clear_performed_jobs
    view_context = ApplicationController.new.view_context
    Main.define_singleton_method(:turbo_stream) do
      Turbo::Streams::TagBuilder.new(view_context)
    end
  end

  test "renders the generated targetless refresh action" do
    assert_equal '<turbo-stream action="refresh"></turbo-stream>', Main.refresh_tag.to_s
  end

  test "renders an explicit typed request id on the refresh action" do
    assert_equal '<turbo-stream request-id="request-123" action="refresh"></turbo-stream>', Main.refresh_tag_for_request.to_s
  end

  test "renders closed method and scroll options on the refresh action" do
    assert_equal '<turbo-stream method="morph" scroll="preserve" action="refresh"></turbo-stream>', Main.refresh_tag_with_display_options.to_s
  end

  test "broadcasts the generated refresh action to the typed stream" do
    assert_broadcasts("todos", 1) do
      Main.broadcast_refresh
    end

    assert_equal '<turbo-stream action="refresh"></turbo-stream>', decoded_broadcasts("todos").last
  end

  test "broadcasts an explicit typed request id to the typed stream" do
    assert_broadcasts("todos", 1) do
      Main.broadcast_refresh_for_request
    end

    assert_equal '<turbo-stream request-id="request-123" action="refresh"></turbo-stream>', decoded_broadcasts("todos").last
  end

  test "broadcasts request, method, and scroll options to the typed stream" do
    assert_broadcasts("todos", 1) do
      Main.broadcast_refresh_with_options
    end

    assert_equal '<turbo-stream request-id="request-123" method="morph" scroll="preserve" action="refresh"></turbo-stream>', decoded_broadcasts("todos").last
  end

  # turbo-rails replaces its refresh debouncer with an immediate one in the
  # test environment, so one call enqueues one job. The debounce itself is
  # turbo-rails behavior and is not tested here.
  test "enqueues and performs one typed delayed refresh broadcast" do
    Main.broadcast_refresh_later_with_options

    assert_enqueued_jobs 1, only: Turbo::Streams::BroadcastStreamJob
    assert_broadcasts("todos", 1) do
      perform_enqueued_jobs only: Turbo::Streams::BroadcastStreamJob
    end

    assert_equal '<turbo-stream request-id="request-123" method="morph" scroll="preserve" action="refresh"></turbo-stream>', decoded_broadcasts("todos").last
  end

  test "enqueues and performs all typed delayed render broadcasts" do
    append_locals = {"domId" => "todo_1", "title" => "Appended later", "completed" => false}
    replace_locals = {"domId" => "todo_1", "title" => "Replaced later", "completed" => true}

    assert_enqueued_jobs 6, only: Turbo::Streams::ActionBroadcastJob do
      Main.broadcast_render_actions_later(append_locals, replace_locals)
    end

    arguments = enqueued_jobs
      .select { |job| job[:job] == Turbo::Streams::ActionBroadcastJob }
      .map { |job| ActiveJob::Arguments.deserialize(job[:args]) }
    assert_equal Array.new(6, "todos"), arguments.map(&:first)
    assert_equal %i[append prepend before after replace update], arguments.map { |args| args.fetch(1).fetch(:action) }
    assert_equal Array.new(6, "todos"), arguments.map { |args| args.fetch(1).fetch(:target) }
    assert_equal Array.new(6, "todos/todo"), arguments.map { |args| args.fetch(1).fetch(:partial) }

    assert_broadcasts("todos", 6) do
      perform_enqueued_jobs only: Turbo::Streams::ActionBroadcastJob
    end

    contents = decoded_broadcasts("todos")
    actions = contents.map { |content| content.match(/action="([^"]+)"/)[1] }
    assert_equal %w[append prepend before after replace update], actions
    assert contents.all? { |content| content.include?('target="todos"') }
    assert_includes contents[0], "Appended later"
    assert_includes contents[4], "Replaced later"
  end

  private

  # The test adapter stores each broadcast as the JSON text that ActionCable
  # sends, so the Turbo Stream markup is a JSON string.
  def decoded_broadcasts(stream)
    broadcasts(stream).map { |content| ActiveSupport::JSON.decode(content) }
  end
end
`);
}

// test/fixtures/rails_model_broadcasts: models with `@:broadcastsRefreshes` and a
// page with `<turbo_stream_from>`. The test reads the stream names from the page
// and never writes one, so a difference between the two sides fails.
function runModelBroadcasts() {
  compileTurboStreams(modelsAppDir, {
    classPath: join(root, "test", "fixtures", "rails_model_broadcasts", "src_haxe"),
    withExample: false,
  });
  writeRailsHostFiles(modelsAppDir, { railties: ["active_job/railtie", "action_cable/engine", "turbo-rails"] });
  writeRuntimeFile(modelsAppDir, "Gemfile", `${readFileSync(join(modelsAppDir, "Gemfile"), "utf8")}gem "turbo-rails", "${turboRailsVersion}"\n`);
  writeRuntimeFile(modelsAppDir, "config/cable.yml", "test:\n  adapter: test\n");
  writeRuntimeFile(modelsAppDir, "test/model_broadcasts_test.rb", `require "test_helper"

class ModelBroadcastsTest < ActiveSupport::TestCase
  include ActionCable::TestHelper
  include ActiveJob::TestHelper

  setup do
    @board = Board.create!(title: "Plan")
    @notice = Notice.create!(text: "Hello")
    page = ApplicationController.render(template: "boards/show", locals: { board: @board, notice: @notice })
    signed = Nokogiri::HTML5.fragment(page).css("turbo-cable-stream-source").map { |source| source["signed-stream-name"] }
    @board_page, @board_comments, @notice_page = signed.map { |name| Turbo::StreamsChannel.verified_stream_name(name) }
  end

  test "the page has the stream names of turbo-rails" do
    names = [[@board], [@board, :comments], [@notice]].map do |streamables|
      Turbo::StreamsChannel.verified_stream_name(Turbo::StreamsChannel.signed_stream_name(streamables))
    end
    assert_equal names, [@board_page, @board_comments, @notice_page]
  end

  test "an association sends each change of a record to the other record" do
    card = nil
    assert_refresh(@board_page) { card = Card.create!(title: "Draw", board: @board) }
    assert_refresh(@board_page) { card.update!(title: "Paint") }
    assert_refresh(@board_page) { card.destroy! }
  end

  # turbo-rails still enqueues its job, and the job broadcasts nothing.
  test "a record without the association reaches no page" do
    assert_silent { Card.create!(title: "Free") }
  end

  test "a method chooses the stream" do
    card = Card.create!(title: "Draw", board: @board)
    assert_refresh(@board_comments) { Comment.create!(body: "Nice", card: card) }
    free = Card.create!(title: "Free")
    assert_silent { Comment.create!(body: "Nobody", card: free) }
  end

  test "a class sends new records to the list and changes to the record" do
    assert_refresh("notices") { Notice.create!(text: "New") }
    assert_refresh(@notice_page) { @notice.update!(text: "Changed") }
    assert_refresh(@notice_page) { @notice.destroy! }
  end

  private

  def assert_silent(&change)
    before = [@board_page, @board_comments, @notice_page].map { |stream| broadcasts(stream).size }
    perform_enqueued_jobs(&change)
    assert_equal before, [@board_page, @board_comments, @notice_page].map { |stream| broadcasts(stream).size }
  end

  def assert_refresh(stream, &change)
    assert_broadcasts(stream, 1) { perform_enqueued_jobs(&change) }
    assert_match(/<turbo-stream[^>]* action="refresh"/, ActiveSupport::JSON.decode(broadcasts(stream).last))
  end
end
`);
  const env = { ...process.env, RAILS_ENV: "test" };
  if (run("bundle", ["check"], { cwd: modelsAppDir, allowFailure: true }).status !== 0) {
    run("bundle", ["install"], { cwd: modelsAppDir });
  }
  run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"], { cwd: modelsAppDir, env });
  const tests = run("bundle", ["exec", "ruby", "bin/rails", "test", "-v"], { cwd: modelsAppDir, allowFailure: true, env });
  requireRailsRanTests({ label: "turbo-streams models", appDir: modelsAppDir, output: `${tests.stdout}${tests.stderr}` });
}

function copyFile(source, relativeTarget) {
  const target = join(runtimeAppDir, relativeTarget);
  mkdirSync(dirname(target), { recursive: true });
  copyFileSync(source, target);
}

function writeFile(relativePath, content) {
  const target = join(runtimeAppDir, relativePath);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, content);
}

function assertRuntimeRubySupportsRails() {
  const rubyVersion = run("ruby", ["-e", "print RUBY_VERSION"], { allowFailure: true }).stdout.trim();
  if (!rubyAtLeast(rubyVersion, "3.3.0")) {
    console.error(`[turbo-streams] REQUIRE_RAILS=1 requires Ruby >= 3.3.0; current ruby is ${rubyVersion || "unknown"}.`);
    process.exit(1);
  }
}

function rubyAtLeast(actual, minimum) {
  const actualParts = actual.split(".").map((part) => Number.parseInt(part, 10));
  const minimumParts = minimum.split(".").map((part) => Number.parseInt(part, 10));
  for (let i = 0; i < minimumParts.length; i += 1) {
    const actualPart = Number.isFinite(actualParts[i]) ? actualParts[i] : 0;
    const minimumPart = minimumParts[i];
    if (actualPart > minimumPart) return true;
    if (actualPart < minimumPart) return false;
  }
  return true;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    encoding: "utf8",
    env: options.env ?? process.env,
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function fail(message) {
  console.error(`[turbo-streams] ERROR: ${message}`);
  process.exit(1);
}

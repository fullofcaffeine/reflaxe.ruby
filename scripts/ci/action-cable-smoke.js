#!/usr/bin/env node

const {
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
  mkdtempSync,
} = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./lib/rails-test-evidence");
const { expectArtifactConstructorRules } = require("./lib/rails-artifact-constructors");
const { compilePrivateStateFixture, copyPrivateStateArtifacts, expectPublicWriterRule } = require("./lib/rails-private-state");
const { tmpdir } = require("node:os");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "action_cable");
const runtimeAppDir = join(root, "test", ".generated", "action_cable_runtime");
const invalidSourceDir = join(root, "test", ".generated", "action_cable_invalid_src");
const invalidOutputDir = join(root, "test", ".generated", "action_cable_invalid_out");
const invalidRawStringSourceDir = join(root, "test", ".generated", "action_cable_invalid_raw_string_src");
const invalidRawStringOutputDir = join(root, "test", ".generated", "action_cable_invalid_raw_string_out");
const invalidConsumerSourceDir = join(root, "test", ".generated", "action_cable_invalid_consumer_src");
const invalidConsumerOutputDir = join(root, "test", ".generated", "action_cable_invalid_consumer_out");
const invalidPerformSourceDir = join(root, "test", ".generated", "action_cable_invalid_perform_src");
const invalidPerformOutputDir = join(root, "test", ".generated", "action_cable_invalid_perform_out");
const invalidClientContractSourceDir = join(root, "test", ".generated", "action_cable_invalid_client_contract_src");
const invalidChannelTestSourceDir = join(root, "test", ".generated", "action_cable_invalid_channel_test_src");
const invalidChannelTestOutputDir = join(root, "test", ".generated", "action_cable_invalid_channel_test_out");
// test/fixtures/rails_channel_callbacks: a channel whose lifecycle callbacks
// are public in Haxe and private in Ruby (haxe_ruby-fj0j.42). Its own `Main`
// would clash with the example's on one class path, so it compiles alone.
const callbacksSourceDir = join(root, "test", "fixtures", "rails_channel_callbacks", "src_haxe");
const callbacksOutputDir = join(root, "test", ".generated", "action_cable_callbacks");
// test/fixtures/rails_private_state: a channel and a connection with private
// Haxe variables (haxe_ruby-fj0j.43). The channel's accessors are private; the
// connection's stay public by default and are private under
// -D reflaxe_ruby_private_members (the second compile).
const privateStateOutputDir = join(root, "test", ".generated", "action_cable_private_state");
const privateMembersOutputDir = join(root, "test", ".generated", "action_cable_private_members");
const jsWorkDir = mkdtempSync(join(tmpdir(), "railshx-action-cable."));
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
let currentStage = "startup";

rmSync(outputDir, { force: true, recursive: true });
rmSync(runtimeAppDir, { force: true, recursive: true });
rmSync(invalidSourceDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });
rmSync(invalidRawStringSourceDir, { force: true, recursive: true });
rmSync(invalidRawStringOutputDir, { force: true, recursive: true });
rmSync(invalidConsumerSourceDir, { force: true, recursive: true });
rmSync(invalidConsumerOutputDir, { force: true, recursive: true });
rmSync(invalidPerformSourceDir, { force: true, recursive: true });
rmSync(invalidPerformOutputDir, { force: true, recursive: true });
rmSync(invalidClientContractSourceDir, { force: true, recursive: true });
rmSync(invalidChannelTestSourceDir, { force: true, recursive: true });
rmSync(invalidChannelTestOutputDir, { force: true, recursive: true });
rmSync(callbacksOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source for ActionCable smoke.");
}

compileActionCable(outputDir);

for (const file of [
  "app/channels/application_cable/connection.rb",
  "app/channels/todos_channel.rb",
  "app/lib/railshx/generated/main.rb",
  "test/generated/channels/application_cable_connection_haxe_test.rb",
  "test/generated/channels/todos_channel_haxe_test.rb",
  "run.rb",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    fail(`Expected ActionCable output file missing: ${fullPath}`);
  }
}
const connectionTestRuby = readFileSync(join(outputDir, "test", "generated", "channels", "application_cable_connection_haxe_test.rb"), "utf8");
for (const expected of [
  /class ApplicationCableConnectionHaxeTest < ActionCable::Connection::TestCase/,
  /tests ApplicationCable::Connection/,
  /self\.connect\(params: \{"token" => "ok"\}\)/,
  /assert_equal\(\{"id" => 42\}, self\.connection\(\)\.current_user\)/,
  /self\.assert_reject_connection \{/,
  /self\.connect\(params: \{"token" => "reject"\}\)/,
]) {
  if (!expected.test(connectionTestRuby)) {
    fail(`Typed ActionCable connection-test output missing expected line: ${expected}`);
  }
}
const channelTestRuby = readFileSync(join(outputDir, "test", "generated", "channels", "todos_channel_haxe_test.rb"), "utf8");
for (const expected of [
  /class TodosChannelHaxeTest < ActionCable::Channel::TestCase/,
  /tests TodosChannel/,
  /self\.stub_connection\(current_user: \{"id" => 42\}\)/,
  /self\.subscribe\(\{"list_id" => "open"\}\)/,
  /self\.assert_has_stream\(\("todos:" \+ "open"\)\)/,
  /self\.assert_no_streams\(\)/,
]) {
  if (!expected.test(channelTestRuby)) {
    fail(`Typed ActionCable channel-test output missing expected line: ${expected}`);
  }
}

const connectionRuby = readFileSync(join(outputDir, "app", "channels", "application_cable", "connection.rb"), "utf8");
for (const expected of [
  /require "action_cable\/engine"/,
  /module ApplicationCable/,
  /class Connection < ActionCable::Connection::Base/,
  /identified_by :current_user/,
  /def connect\(\)/,
  /request\.params\["token"\]/,
  /self\.reject_unauthorized_connection\(\)/,
  /self\.current_user = \{"id" => 42\}/,
]) {
  if (!expected.test(connectionRuby)) {
    fail(`ActionCable connection output missing expected line: ${expected}`);
  }
}
const channelRuby = readFileSync(join(outputDir, "app", "channels", "todos_channel.rb"), "utf8");
for (const expected of [
  /require "action_cable\/engine"/,
  /class TodosChannel < ActionCable::Channel::Base/,
  /def subscribed\(\)/,
  /params\["list_id"\]/,
  /if \(\(user(?:__hx\d+)? == nil\) \|\| \(list_id(?:__hx\d+)? == "reject"\)\)/,
  /self\.reject\(\)/,
  /self\.stream_from/,
  /user(?:__hx\d+)? = current_user\n/,
  /def unsubscribed\(\)/,
  /self\.stop_all_streams\(\)/,
  /def ping\(\)/,
  /self\.reply\(\{"title" => "pong", "completed" => false\}\)/,
  /self\.transmit\(payload(?:__hx\d+)?\)/,
  /def self\.announce\(list_id(?:__hx\d+)?, title(?:__hx\d+)?\)/,
  /ActionCable\.server\.broadcast/,
  /\{"title" => title(?:__hx\d+)?, "completed" => false\}/,
]) {
  if (!expected.test(channelRuby)) {
    fail(`ActionCable channel output missing expected line: ${expected}`);
  }
}
for (const forbidden of [/ChannelRef/, /def self\.client/, /def client/]) {
  if (forbidden.test(channelRuby)) {
    fail(`ActionCable channel output leaked the browser-only typed client reference: ${forbidden}`);
  }
}
// The public Haxe lifecycle callbacks are below the Ruby `private` line, so
// ActionCable's `action_methods` does not list them (haxe_ruby-fj0j.42).
assertLifecycleCallbacksPrivate("TodosChannel", channelRuby);

compileChannelCallbacksFixture();
const callbacksRuby = readFileSync(join(callbacksOutputDir, "app", "channels", "presence_channel.rb"), "utf8");
assertLifecycleCallbacksPrivate("PresenceChannel", callbacksRuby);
// A call of the private callback on another receiver must use `__send__`;
// `channel.subscribed` would raise NoMethodError.
if (!/def self\.replay\(channel\)\n\s*channel\.__send__\(:subscribed\)/.test(callbacksRuby)) {
  fail("PresenceChannel.replay does not call the private subscribed through __send__.");
}
if (!/\n  def appear\(\)[\s\S]*\n  private\n/.test(callbacksRuby)) {
  fail("PresenceChannel lost its public action appear.");
}

const roomRuby = readFileSync(join(callbacksOutputDir, "app", "channels", "room_presence_channel.rb"), "utf8");
if (!roomRuby.includes("class RoomPresenceChannel < PresenceChannel\n")) {
  fail("A channel that extends another channel lost its parent.");
}

assertNamespacedChannelNameParity();
assertNamespacedChannelNameParity("Watch::LogChannel");

const mainRuby = readFileSync(join(outputDir, "app", "lib", "railshx", "generated", "main.rb"), "utf8");
if (!/TodosChannel\.announce\("open", "Typed cable payload"\)/.test(mainRuby)) {
  fail("ActionCable main output missing typed broadcast call.");
}

for (const file of [
  "app/channels/application_cable/connection.rb",
  "app/channels/todos_channel.rb",
  "app/lib/railshx/generated/main.rb",
  "test/generated/channels/application_cable_connection_haxe_test.rb",
  "test/generated/channels/todos_channel_haxe_test.rb",
  "run.rb",
]) {
  const result = run("ruby", ["-c", join(outputDir, file)], { allowFailure: true });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
}

compileClient();
compileGenericChannelClient();
writeInvalidFixtures();
writeInvalidRawStringFixtures();
writeInvalidConsumerFixtures();
writeInvalidPerformFixtures();
writeInvalidClientContractFixtures();
writeInvalidChannelTestFixtures();

for (const [main, expected] of [
  ["InvalidChannelTestContractMain", /generic params and payload must exactly match/],
  ["InvalidChannelTestOwnerMain", /expects a class annotated with @:railsChannel/],
  ["InvalidChannelTestRspecMain", /currently support only the rails\.minitest adapter/],
  ["InvalidConnectionTestOwnerMain", /expects a class annotated with @:railsCableConnection/],
  ["InvalidConnectionTestRspecMain", /currently support only the rails\.minitest adapter/],
  ["InvalidConnectionTestValueMain", /String should be Int|Int should be String|Cannot unify/],
  // `stubConnection` takes the value type of its identifier token.
  ["InvalidChannelTestStubValueMain", /should be channels\.CurrentCableUser|has no field id|Cannot unify/],
]) {
  const result = compileActionCable(invalidChannelTestOutputDir, {
    classPath: invalidChannelTestSourceDir,
    main,
    allowFailure: true,
  });
  if (result.status === 0 || !expected.test(result.stderr + result.stdout)) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`${main} did not fail with its expected channel-test diagnostic.`);
  }
}

// The metadata of a test names its channel or connection. The compiler reads it
// after typing, when the imports of the file no longer apply. An imported name
// once ended the compile with "Uncaught exception Type not found". The names in
// `test_haxe` are full paths, so these fixtures use the imports.
for (const [main, names, unknown] of [
  ["ImportedOwnerNamesMain", ["TodosChannel", "ApplicationCableConnection"], null],
  ["AliasedOwnerNamesMain", ["Renamed", "RenamedConnection"], null],
  ["UnknownChannelMain", ["TodoChannel", "ApplicationCableConnection"], "TodoChannel"],
  ["UnknownConnectionMain", ["TodosChannel", "channels.CableConnection"], "channels.CableConnection"],
]) {
  const lines = [
    "import channels.ApplicationCableConnection;",
    "import channels.ApplicationCableConnection as RenamedConnection;",
    "import channels.TodosChannel;",
    "import channels.TodosChannel as Renamed;",
    "import channels.TodosChannel.TodoBroadcast;",
    "import channels.TodosChannel.TodoSubscriptionParams;",
    `@:railsChannelTest(${names[0]})`,
    '@:railsTest("channels/imported_channel_test")',
    "class ImportedChannelTest extends rails.test.ChannelTestCase<TodoSubscriptionParams, TodoBroadcast> {",
    "\t@:test public function passes():Void {}",
    "}",
    `@:railsConnectionTest(${names[1]})`,
    '@:railsTest("channels/imported_connection_test")',
    "class ImportedConnectionTest extends rails.test.ConnectionTestCase {",
    "\t@:test public function passes():Void {}",
    "}",
    `class ${main} {`,
    "\tstatic function main():Void { var tests:Array<Class<Dynamic>> = [ImportedChannelTest, ImportedConnectionTest]; }",
    "}",
    "",
  ];
  writeFileSync(join(invalidChannelTestSourceDir, `${main}.hx`), lines.join("\n"));
  const result = compileActionCable(invalidChannelTestOutputDir, { classPath: invalidChannelTestSourceDir, main, allowFailure: true });
  const output = `${result.stdout}${result.stderr}`;
  let problem = null;
  if (unknown == null) {
    const generated = (name) => join(invalidChannelTestOutputDir, "test", "generated", "channels", name);
    if (result.status !== 0) {
      problem = "did not compile";
    } else if (!readFileSync(generated("imported_channel_test.rb"), "utf8").includes("tests TodosChannel")
      || !readFileSync(generated("imported_connection_test.rb"), "utf8").includes("tests ApplicationCable::Connection")) {
      problem = "does not name the channel and the connection in Ruby";
    }
  } else {
    const line = lines.findIndex((text) => text.includes(`Test(${unknown})`));
    const position = `${main}.hx:${line + 1}: characters ${lines[line].indexOf(unknown) + 1}-`;
    const reported = output.split("\n").some((text) => text.includes(position) && text.includes(`Type not found : ${unknown}`));
    if (result.status === 0 || !reported || output.includes("Uncaught exception")) problem = `did not report the unknown name at ${position}`;
  }
  if (problem != null) {
    process.stdout.write(output);
    fail(`${main} ${problem}.`);
  }
}

const invalidPayload = compileActionCable(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidPayloadMain",
  allowFailure: true,
});
if (invalidPayload.status === 0) {
  fail("Expected invalid ActionCable payload compile to fail.");
}
if (!/has no field completed|completed/.test(invalidPayload.stderr + invalidPayload.stdout)) {
  process.stdout.write(invalidPayload.stdout);
  process.stderr.write(invalidPayload.stderr);
  fail("Invalid ActionCable payload failed for an unexpected reason.");
}

const invalidParam = compileActionCable(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidParamMain",
  allowFailure: true,
});
if (invalidParam.status === 0) {
  fail("Expected invalid ActionCable param compile to fail.");
}
if (!/String should be Int|Cannot unify|Int should be String/.test(invalidParam.stderr + invalidParam.stdout)) {
  process.stdout.write(invalidParam.stdout);
  process.stderr.write(invalidParam.stderr);
  fail("Invalid ActionCable param failed for an unexpected reason.");
}

const invalidChannel = compileActionCable(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidChannelMain",
  allowFailure: true,
});
if (invalidChannel.status === 0) {
  fail("Expected missing subscribed() ActionCable channel compile to fail.");
}
if (!/@:railsChannel classes must define an instance subscribed\(\) method/.test(invalidChannel.stderr + invalidChannel.stdout)) {
  process.stdout.write(invalidChannel.stdout);
  process.stderr.write(invalidChannel.stderr);
  fail("Invalid ActionCable channel failed for an unexpected reason.");
}

const invalidRawParam = compileActionCable(invalidRawStringOutputDir, {
  classPath: invalidRawStringSourceDir,
  main: "InvalidRawParamMain",
  allowFailure: true,
});
if (invalidRawParam.status === 0) {
  fail("Expected raw string ActionCable param compile to fail.");
}
if (!/String should be rails\.action_cable\.SubscriptionParam|SubscriptionParam|Cannot unify/.test(invalidRawParam.stderr + invalidRawParam.stdout)) {
  process.stdout.write(invalidRawParam.stdout);
  process.stderr.write(invalidRawParam.stderr);
  fail("Raw string ActionCable param failed for an unexpected reason.");
}

const invalidRawStream = compileActionCable(invalidRawStringOutputDir, {
  classPath: invalidRawStringSourceDir,
  main: "InvalidRawStreamMain",
  allowFailure: true,
});
if (invalidRawStream.status === 0) {
  fail("Expected raw string ActionCable stream compile to fail.");
}
if (!/String should be rails\.action_cable\.Stream|Stream|Cannot unify/.test(invalidRawStream.stderr + invalidRawStream.stdout)) {
  process.stdout.write(invalidRawStream.stdout);
  process.stderr.write(invalidRawStream.stderr);
  fail("Raw string ActionCable stream failed for an unexpected reason.");
}

const invalidRawIdentifier = compileActionCable(invalidRawStringOutputDir, {
  classPath: invalidRawStringSourceDir,
  main: "InvalidRawIdentifierMain",
  allowFailure: true,
});
if (invalidRawIdentifier.status === 0) {
  fail("Expected raw string ActionCable connection identifier compile to fail.");
}
if (!/String should be rails\.action_cable\.ConnectionIdentifier|ConnectionIdentifier|Cannot unify/.test(invalidRawIdentifier.stderr + invalidRawIdentifier.stdout)) {
  process.stdout.write(invalidRawIdentifier.stdout);
  process.stderr.write(invalidRawIdentifier.stderr);
  fail("Raw string ActionCable connection identifier failed for an unexpected reason.");
}

const invalidConsumer = compileClient({
  classPath: invalidConsumerSourceDir,
  main: "InvalidConsumerMain",
  allowFailure: true,
});
if (invalidConsumer.status === 0) {
  fail("Expected raw object ActionCable consumer compile to fail.");
}
if (!/rails\.action_cable\.Consumer|Consumer|Cannot unify/.test(invalidConsumer.stderr + invalidConsumer.stdout)) {
  process.stdout.write(invalidConsumer.stdout);
  process.stderr.write(invalidConsumer.stderr);
  fail("Raw object ActionCable consumer failed for an unexpected reason.");
}

const invalidRawPerform = compileClient({
  classPath: invalidPerformSourceDir,
  main: "InvalidRawPerformMain",
  allowFailure: true,
});
if (invalidRawPerform.status === 0) {
  fail("Expected raw string ActionCable perform action compile to fail.");
}
if (!/rails\.action_cable\.Action|Action|Cannot unify/.test(invalidRawPerform.stderr + invalidRawPerform.stdout)) {
  process.stdout.write(invalidRawPerform.stdout);
  process.stderr.write(invalidRawPerform.stderr);
  fail("Raw string ActionCable perform action failed for an unexpected reason.");
}

const invalidPerformPayload = compileClient({
  classPath: invalidPerformSourceDir,
  main: "InvalidPerformPayloadMain",
  allowFailure: true,
});
if (invalidPerformPayload.status === 0) {
  fail("Expected invalid ActionCable perform payload compile to fail.");
}
if (!/has no field title|title|Cannot unify/.test(invalidPerformPayload.stderr + invalidPerformPayload.stdout)) {
  process.stdout.write(invalidPerformPayload.stdout);
  process.stderr.write(invalidPerformPayload.stderr);
  fail("Invalid ActionCable perform payload failed for an unexpected reason.");
}

const invalidRawChannelRef = compileClient({
  classPath: invalidClientContractSourceDir,
  main: "InvalidRawChannelRefMain",
  allowFailure: true,
});
if (invalidRawChannelRef.status === 0) {
  fail("Expected a raw ActionCable channel string to fail the typed client-ref contract.");
}
if (!/ChannelRef|String should be rails\.action_cable\.ChannelRef|Cannot unify/.test(invalidRawChannelRef.stderr + invalidRawChannelRef.stdout)) {
  process.stdout.write(invalidRawChannelRef.stdout);
  process.stderr.write(invalidRawChannelRef.stderr);
  fail("Raw ActionCable channel ref failed for an unexpected reason.");
}

const invalidNonChannelRef = compileClient({
  classPath: invalidClientContractSourceDir,
  main: "InvalidNonChannelRefMain",
  allowFailure: true,
});
if (invalidNonChannelRef.status === 0) {
  fail("Expected a non-@:railsChannel class to lack a typed client reference.");
}
if (!/has no field client|client/.test(invalidNonChannelRef.stderr + invalidNonChannelRef.stdout)) {
  process.stdout.write(invalidNonChannelRef.stdout);
  process.stderr.write(invalidNonChannelRef.stderr);
  fail("Non-channel client ref failed for an unexpected reason.");
}

const invalidClientParams = compileClient({
  classPath: invalidClientContractSourceDir,
  main: "InvalidClientParamsMain",
  allowFailure: true,
});
if (invalidClientParams.status === 0) {
  fail("Expected typed ActionCable client params to reject the wrong field type.");
}
if (!/String should be Int|Int should be String|Cannot unify|listId/.test(invalidClientParams.stderr + invalidClientParams.stdout)) {
  process.stdout.write(invalidClientParams.stdout);
  process.stderr.write(invalidClientParams.stderr);
  fail("Invalid ActionCable client params failed for an unexpected reason.");
}

const invalidClientPayload = compileClient({
  classPath: invalidClientContractSourceDir,
  main: "InvalidClientPayloadMain",
  allowFailure: true,
});
if (invalidClientPayload.status === 0) {
  fail("Expected typed ActionCable received callbacks to reject the wrong payload type.");
}
if (!/TodoBroadcast|Int|Cannot unify|received/.test(invalidClientPayload.stderr + invalidClientPayload.stdout)) {
  process.stdout.write(invalidClientPayload.stdout);
  process.stderr.write(invalidClientPayload.stderr);
  fail("Invalid ActionCable client payload failed for an unexpected reason.");
}

// A constructor of a channel or an ActionCable connection that Rails creates itself never ran, so its code
// and an instance variable's initial value are refused (RHX2029,
// haxe_ruby-5ef1.48); a constructor that only calls super keeps its output.
stage("channel and connection constructor rules", () => {
  expectArtifactConstructorRules("channel", { workRoot: invalidOutputDir, label: "action-cable" });
  expectArtifactConstructorRules("connection", { workRoot: invalidOutputDir, label: "action-cable" });
});

stage("private state fixture", () => {
  compilePrivateStateFixture(privateStateOutputDir, "action-cable");
  compilePrivateStateFixture(privateMembersOutputDir, "action-cable", ["reflaxe_ruby_private_members"]);
});
// A public channel variable keeps its public accessor and warns (RHX2033).
stage("public channel variable rule", () => expectPublicWriterRule("channel", { workRoot: invalidOutputDir, label: "action-cable" }));
stage("runtime materialization", materializeRuntimeRailsApp);
stage("runtime ruby syntax", () => syntaxCheck([
  "app/channels/todos_channel.rb",
  "app/channels/presence_channel.rb",
  "test/channels/presence_channel_test.rb",
  "app/channels/tally_channel.rb",
  "test/channels/tally_channel_test.rb",
  "test/support/tally_connection.rb",
  "test/support/tally_connection_private_members.rb",
  "test/channels/tally_connection_test.rb",
  "app/channels/application_cable/connection.rb",
  "config/application.rb",
  "config/environment.rb",
  "test/channels/todos_channel_test.rb",
  "test/generated/channels/application_cable_connection_haxe_test.rb",
  "test/generated/channels/todos_channel_haxe_test.rb",
]));

const bundleProbe = stage("runtime bundle probe", () => run("bundle", ["check"], {
  cwd: runtimeAppDir,
  allowFailure: true,
}));
if (bundleProbe.status !== 0) {
  if (requireRails) {
    assertRuntimeRubySupportsRails();
    process.stdout.write("[action-cable] Rails bundle missing; running bundle install because REQUIRE_RAILS=1.\n");
    stage("runtime bundle install", () => run("bundle", ["install"], { cwd: runtimeAppDir }));
  } else {
    process.stdout.write("[action-cable] Rails bundle is not available for the generated ActionCable app; skipped runtime Rails test pass.\n");
    process.stdout.write("[action-cable] Set REQUIRE_RAILS=1 to install app gems and make this lane mandatory.\n");
    process.exit(0);
  }
}

// `-v` prints one line for each test. The lane requires a passing line for
// every test of the app, and the Haxe-authored channel and connection tests
// must be in the app (see lib/rails-test-evidence.js).
const runtimeChannelTests = stage("runtime channel tests", () => run("bundle", ["exec", "rails", "test", "-v"], {
  cwd: runtimeAppDir,
  allowFailure: true,
  env: { ...process.env, RAILS_ENV: "test" },
}));
requireRailsRanTests({
  label: "action-cable",
  appDir: runtimeAppDir,
  requiredFiles: [
    "test/generated/channels/application_cable_connection_haxe_test.rb",
    "test/generated/channels/todos_channel_haxe_test.rb",
  ],
  output: `${runtimeChannelTests.stdout}${runtimeChannelTests.stderr}`,
});

console.log("[action-cable] OK");

// Why: the server constant comes from the Ruby compiler
// (reflaxe.ruby.rails.RailsArtifactNamespace), but the browser channel name
// comes from a copy of that rule in rails.macros.ChannelMacro, because client
// builds do not load the Ruby compiler classpath. A subscription only reaches
// the channel when both agree, so one namespaced channel is compiled both ways.
function assertNamespacedChannelNameParity(native = null) {
  const sourceDir = join(jsWorkDir, "namespaced_channel_src");
  const expected = native ?? "AdminArea::AuditChannel";
  const file = native === null ? "admin_area/audit_channel.rb" : "watch/log_channel.rb";
  const rubyOut = join(jsWorkDir, "namespaced_channel_ruby");
  const jsOut = join(jsWorkDir, "namespaced_channel.js");
  mkdirSync(join(sourceDir, "channels", "admin_area"), { recursive: true });
  writeFileSync(join(sourceDir, "channels", "admin_area", "AuditChannel.hx"), [
    "package channels.admin_area;",
    "",
    "import rails.action_cable.Channel;",
    "",
    "typedef AuditParams = {",
    "\tvar room:String;",
    "}",
    "",
    "typedef AuditBroadcast = {",
    "\tvar title:String;",
    "}",
    "",
    "@:railsChannel",
    ...(native === null ? [] : [`@:native("${native}")`]),
    "class AuditChannel extends Channel<AuditParams, AuditBroadcast> {",
    "\tpublic function subscribed():Void {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(sourceDir, "NamespacedServerMain.hx"), [
    "import channels.admin_area.AuditChannel;",
    "",
    "class NamespacedServerMain {",
    "\tstatic function main():Void {",
    "\t\tvar channel:Class<AuditChannel> = AuditChannel;",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(sourceDir, "NamespacedClientMain.hx"), [
    "import channels.admin_area.AuditChannel;",
    "import rails.action_cable.Consumer;",
    "",
    "class NamespacedClientMain {",
    "\tstatic function main():Void {",
    "\t\tAuditChannel.client.subscribe(Consumer.create(), {room: \"a\"}, {",
    "\t\t\tconnected: function():Void {},",
    "\t\t\tdisconnected: function():Void {},",
    "\t\t\treceived: function(payload):Void {}",
    "\t\t});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  compileActionCable(rubyOut, { classPath: sourceDir, main: "NamespacedServerMain" });
  const channelPath = join(rubyOut, "app", "channels", file);
  if (!existsSync(channelPath)) {
    fail(`Namespaced ActionCable channel was not written to app/channels/${file}.`);
  }
  const constant = /^class (\S+) < ActionCable::Channel::Base$/m.exec(readFileSync(channelPath, "utf8"))?.[1];
  if (constant !== expected) {
    fail(`Namespaced ActionCable channel declared ${constant}, expected ${expected}.`);
  }
  run("haxe", ["-cp", join(root, "std"), "-cp", sourceDir, "-main", "NamespacedClientMain", "-js", jsOut, "--dce=full"]);
  if (!readFileSync(jsOut, "utf8").includes(`channel : "${constant}"`)) {
    fail(`ActionCable client channel name does not match the server constant ${constant}; keep ChannelMacro in step with RailsArtifactNamespace.`);
  }
}

function compileActionCable(targetDir, options = {}) {
  const args = [
    "-D",
    `ruby_output=${targetDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_rails",
    "-cp",
    join(root, "src"),
    "-cp",
    options.classPath ?? join(root, "examples", "action_cable"),
    "-cp",
    join(root, "examples", "action_cable"),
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

// The same compile as the `rails_channel_callbacks` snapshot case.
function compileChannelCallbacksFixture() {
  const result = run("haxe", [
    "-D", `ruby_output=${callbacksOutputDir}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_strict_examples",
    "-D", "reflaxe_ruby_rails",
    "-cp", join(root, "src"),
    "-cp", callbacksSourceDir,
    "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", "Main",
  ], { allowFailure: true });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail("The rails_channel_callbacks fixture did not compile.");
  }
}

// `subscribed` and `unsubscribed` must be defined after the class's single
// `private` line, whatever their Haxe visibility.
function assertLifecycleCallbacksPrivate(label, ruby) {
  const privateAt = ruby.indexOf("\n  private\n");
  for (const callback of ["subscribed", "unsubscribed"]) {
    const definedAt = ruby.indexOf(`\n  def ${callback}()`);
    if (definedAt < 0 || privateAt < 0 || definedAt < privateAt) {
      fail(`${label} must define ${callback} below its Ruby private line, so that a client cannot perform it.`);
    }
  }
}

function compileClient(options = {}) {
  const srcDir = options.classPath ?? join(jsWorkDir, "src");
  const outFile = join(jsWorkDir, `${options.main ?? "cable_client"}.js`);
  mkdirSync(srcDir, { recursive: true });
  if (!options.classPath) {
    writeFileSync(join(srcDir, "CableClientMain.hx"), [
      "import client.TodosCableClient;",
      "import rails.action_cable.Consumer;",
      "class CableClientMain {",
      "\tstatic function main():Void {",
      "\t\tvar consumer = Consumer.create();",
      "\t\tTodosCableClient.subscribe(consumer, \"open\", function(title) {});",
      "\t}",
      "}",
      "",
    ].join("\n"));
  }
  const result = run("haxe", [
    "-cp",
    join(root, "std"),
    "-cp",
    join(root, "examples", "action_cable"),
    "-cp",
    srcDir,
    "-main",
    options.main ?? "CableClientMain",
    "-js",
    outFile,
    "--dce=full",
  ], { allowFailure: options.allowFailure });
  if (options.allowFailure) {
    return result;
  }
  const js = readFileSync(outFile, "utf8");
  for (const expected of [
    "ActionCable.createConsumer()",
    'consumer.subscriptions.create(Object.assign({ channel : "TodosChannel"},',
    "subscription.perform(\"ping\",{ title : \"client ping\"})",
    "TodosChannel",
    "received",
  ]) {
    if (!js.includes(expected)) {
      fail(`ActionCable JS client output missing ${expected}`);
    }
  }
  for (const forbidden of ["channels_TodosChannel", "rails_action_$cable_ChannelRef", "Object.assign({ channel : channel}, params)"]) {
    if (js.includes(forbidden)) {
      fail(`ActionCable JS client output leaked a server class, wrapper, or unchecked channel seam: ${forbidden}`);
    }
  }
  const nodeProbe = [
    "global.ActionCable = {",
    "  createConsumer: function() {",
    "    return { subscriptions: { create: function(identifier, callbacks) {",
    "      if (identifier.channel !== 'TodosChannel' || identifier.list_id !== 'open' || 'listId' in identifier) throw new Error('typed identifier mismatch');",
    "      if (typeof callbacks.received !== 'function') throw new Error('typed callback missing');",
    "      callbacks.received({ title: 'runtime', completed: false });",
    "      return { perform: function(action, data) {",
    "        if (action !== 'ping' || data.title !== 'client ping') throw new Error('typed action mismatch');",
    "      } };",
    "    } } };",
    "  }",
    "};",
    `require(${JSON.stringify(outFile)});`,
  ].join("\n");
  run("node", ["-e", nodeProbe]);
  // An importmap sets no global, so an app with one lets the client import the module of Rails.
  const cableImport = 'import * as ActionCableRuntime from "@rails/actioncable"';
  if (compileGenesClient(srcDir).includes("@rails/actioncable")) {
    fail("ActionCable Genes client must use the global ActionCable without -D reflaxe_ruby_actioncable_import.");
  }
  if (!compileGenesClient(srcDir, ["-D", "reflaxe_ruby_actioncable_import"]).includes(cableImport)) {
    fail(`ActionCable Genes client must write ${cableImport} with -D reflaxe_ruby_actioncable_import.`);
  }
  checkParamKeys();
  return result;
}

// The browser sends each param under the name that the compiled channel reads.
// The rule is in `std` and in the compiler, because a client build has no compiler.
function checkParamKeys() {
  writeFileSync(join(jsWorkDir, "ParamKeys.hx"), [
    "@:access(rails.action_cable)",
    "class ParamKeys {",
    "\tstatic function main():Void {",
    '\t\tfor (name in ["roomId", "id", "userID", "HTMLPage", "htmlBody2Text", "room_id", "aB", "x2Y", "ABTest"]) {',
    "\t\t\tvar sent = rails.action_cable.SubscriptionParams.railsKey(name);",
    "\t\t\tvar read = reflaxe.ruby.naming.RubyNaming.toSnakeCase(name);",
    '\t\t\tif (sent != read) throw name + ": the browser sends " + sent + ", and the channel reads " + read;',
    "\t\t}",
    "\t}",
    "}",
    "",
  ].join("\n"));
  run("haxe", ["-cp", jsWorkDir, "-cp", join(root, "std"), "-cp", join(root, "src"), "-D", "reflaxe_runtime", "-main", "ParamKeys", "-js", join(jsWorkDir, "param_keys.js")]);
  run("node", [join(jsWorkDir, "param_keys.js")]);
}

/** Returns the JavaScript of `rails.action_cable.Consumer`. **/
function compileGenesClient(srcDir, defines = []) {
  const outDir = join(jsWorkDir, "genes");
  const outFile = join(outDir, "_cable_client_tmp.js");
  mkdirSync(outDir, { recursive: true });
  run("haxe", [
    "-lib",
    "railshx.client",
    "-lib",
    "genes",
    "-D",
    "js-es=6",
    "--macro",
    "genes.Generator.use()",
    ...defines,
    "-cp",
    join(root, "examples", "action_cable"),
    "-cp",
    srcDir,
    "-main",
    "CableClientMain",
    "-js",
    outFile,
    "--dce=full",
  ]);
  const clientModule = join(outDir, "client", "TodosCableClient.js");
  if (!existsSync(clientModule)) {
    fail("ActionCable Genes client did not emit client/TodosCableClient.js.");
  }
  const js = readFileSync(clientModule, "utf8");
  for (const expected of ['"channel": "TodosChannel"', "consumer.subscriptions.create", "payload.title"]) {
    if (!js.includes(expected)) {
      fail(`ActionCable Genes client output missing ${expected}`);
    }
  }
  if (existsSync(join(outDir, "channels", "TodosChannel.js")) || js.includes("ChannelRef")) {
    fail("ActionCable Genes client emitted the server channel or a ChannelRef runtime wrapper.");
  }
  return readFileSync(join(outDir, "rails", "action_cable", "Consumer.js"), "utf8");
}

function compileGenericChannelClient() {
  const srcDir = join(jsWorkDir, "generic-channel-src");
  const outFile = join(jsWorkDir, "generic_channel_client.js");
  mkdirSync(srcDir, { recursive: true });
  writeFileSync(join(srcDir, "GenericChannelMain.hx"), [
    "import rails.action_cable.Channel;",
    "import rails.action_cable.Consumer;",
    "typedef GenericParams = { var roomId:String; }",
    "typedef GenericPayload = { var title:String; }",
    "class GenericChannelBase<TParams, TPayload> extends Channel<TParams, TPayload> {}",
    "@:railsChannel",
    "class GenericChannel extends GenericChannelBase<GenericParams, GenericPayload> {",
    "\tpublic function subscribed():Void {}",
    "}",
    "class GenericChannelMain {",
    "\tstatic function main():Void {",
    "\t\tGenericChannel.client.subscribe(Consumer.create(), {roomId: \"main\"}, {",
    "\t\t\treceived: function(payload):Void { trace(payload.title); }",
    "\t\t});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  run("haxe", [
    "-cp",
    join(root, "std"),
    "-cp",
    srcDir,
    "-main",
    "GenericChannelMain",
    "-js",
    outFile,
    "--dce=full",
  ]);
  const js = readFileSync(outFile, "utf8");
  for (const expected of ['channel : "GenericChannel"', "roomId", "payload.title"]) {
    if (!js.includes(expected)) {
      fail(`Generic-base ActionCable client output missing ${expected}`);
    }
  }
  if (js.includes("ChannelRef") || js.includes("GenericChannel = function")) {
    fail("Generic-base ActionCable client emitted a ChannelRef wrapper or server channel class.");
  }
}

function writeInvalidFixtures() {
  mkdirSync(invalidSourceDir, { recursive: true });
  writeFileSync(join(invalidSourceDir, "InvalidPayloadMain.hx"), [
    "import rails.ActionCable;",
    "import channels.TodosChannel.TodoCable;",
    "class InvalidPayloadMain {",
    "\tstatic function main():Void {",
    "\t\tActionCable.broadcast(TodoCable.listStream(\"open\"), {title: \"missing completed\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidParamMain.hx"), [
    "import channels.TodosChannel.TodoCable;",
    "import rails.action_cable.Channel;",
    "import channels.TodosChannel.TodoBroadcast;",
    "import channels.TodosChannel.TodoSubscriptionParams;",
    "@:railsChannel",
    "class BadParamChannel extends Channel<TodoSubscriptionParams, TodoBroadcast> {",
    "\tpublic function subscribed():Void {",
    "\t\tvar wrong:Int = param(TodoCable.listId());",
    "\t}",
    "}",
    "class InvalidParamMain { static function main():Void {} }",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidChannelMain.hx"), [
    "import rails.action_cable.Channel;",
    "import channels.TodosChannel.TodoBroadcast;",
    "import channels.TodosChannel.TodoSubscriptionParams;",
    "@:railsChannel",
    "class MissingSubscribedChannel extends Channel<TodoSubscriptionParams, TodoBroadcast> {}",
    "class InvalidChannelMain { static function main():Void {} }",
    "",
  ].join("\n"));
}

function writeInvalidRawStringFixtures() {
  mkdirSync(invalidRawStringSourceDir, { recursive: true });
  writeFileSync(join(invalidRawStringSourceDir, "InvalidRawParamMain.hx"), [
    "import rails.action_cable.Channel;",
    "import channels.TodosChannel.TodoBroadcast;",
    "import channels.TodosChannel.TodoSubscriptionParams;",
    "@:railsChannel",
    "class RawParamChannel extends Channel<TodoSubscriptionParams, TodoBroadcast> {",
    "\tpublic function subscribed():Void {",
    "\t\tvar listId = param(\"listId\");",
    "\t}",
    "}",
    "class InvalidRawParamMain { static function main():Void {} }",
    "",
  ].join("\n"));
  writeFileSync(join(invalidRawStringSourceDir, "InvalidRawStreamMain.hx"), [
    "import rails.ActionCable;",
    "class InvalidRawStreamMain {",
    "\tstatic function main():Void {",
    "\t\tActionCable.broadcast(\"todos:open\", {title: \"raw\", completed: false});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidRawStringSourceDir, "InvalidRawIdentifierMain.hx"), [
    "import rails.action_cable.Connection;",
    "import rails.macros.CableConnectionDsl.*;",
    "@:railsCableConnection",
    "class RawIdentifierConnection extends Connection {",
    "\tstatic final identifiers = {",
    "\t\tidentifiedBy(\"currentUser\");",
    "\t};",
    "\tpublic function connect():Void {}",
    "}",
    "class InvalidRawIdentifierMain { static function main():Void {} }",
    "",
  ].join("\n"));
}

function writeInvalidConsumerFixtures() {
  mkdirSync(invalidConsumerSourceDir, { recursive: true });
  writeFileSync(join(invalidConsumerSourceDir, "InvalidConsumerMain.hx"), [
    "import client.TodosCableClient;",
    "class InvalidConsumerMain {",
    "\tstatic function main():Void {",
    "\t\tTodosCableClient.subscribe({}, \"open\", function(title) {});",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function writeInvalidPerformFixtures() {
  mkdirSync(invalidPerformSourceDir, { recursive: true });
  writeFileSync(join(invalidPerformSourceDir, "InvalidRawPerformMain.hx"), [
    "import channels.TodosChannel;",
    "import rails.action_cable.Consumer;",
    "class InvalidRawPerformMain {",
    "\tstatic function main():Void {",
    "\t\tvar subscription = TodosChannel.client.subscribe(Consumer.create(), {listId: \"open\"}, {});",
    "\t\tsubscription.perform(\"ping\", {title: \"raw action string\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidPerformSourceDir, "InvalidPerformPayloadMain.hx"), [
    "import channels.TodosChannel;",
    "import channels.TodosChannel.TodoCable;",
    "import rails.action_cable.Consumer;",
    "class InvalidPerformPayloadMain {",
    "\tstatic function main():Void {",
    "\t\tvar subscription = TodosChannel.client.subscribe(Consumer.create(), {listId: \"open\"}, {});",
    "\t\tsubscription.perform(TodoCable.pingAction(), {missingTitle: \"bad payload\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function writeInvalidClientContractFixtures() {
  mkdirSync(invalidClientContractSourceDir, { recursive: true });
  writeFileSync(join(invalidClientContractSourceDir, "InvalidRawChannelRefMain.hx"), [
    "import channels.TodosChannel.TodoBroadcast;",
    "import channels.TodosChannel.TodoSubscriptionParams;",
    "import rails.action_cable.ChannelRef;",
    "class InvalidRawChannelRefMain {",
    "\tstatic function main():Void {",
    "\t\tvar ref:ChannelRef<TodoSubscriptionParams, TodoBroadcast> = \"TodosChannel\";",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidClientContractSourceDir, "InvalidNonChannelRefMain.hx"), [
    "class PlainClientClass {}",
    "class InvalidNonChannelRefMain {",
    "\tstatic function main():Void {",
    "\t\tvar ref = PlainClientClass.client;",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidClientContractSourceDir, "InvalidClientParamsMain.hx"), [
    "import channels.TodosChannel;",
    "import rails.action_cable.Consumer;",
    "class InvalidClientParamsMain {",
    "\tstatic function main():Void {",
    "\t\tTodosChannel.client.subscribe(Consumer.create(), {listId: 7}, {});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidClientContractSourceDir, "InvalidClientPayloadMain.hx"), [
    "import channels.TodosChannel;",
    "import rails.action_cable.Consumer;",
    "class InvalidClientPayloadMain {",
    "\tstatic function main():Void {",
    "\t\tTodosChannel.client.subscribe(Consumer.create(), {listId: \"open\"}, {",
    "\t\t\treceived: function(payload:Int):Void {}",
    "\t\t});",
    "\t}",
    "}",
    "",
  ].join("\n"));
}

function writeInvalidChannelTestFixtures() {
  mkdirSync(invalidChannelTestSourceDir, { recursive: true });
  const commonImports = [
    "import channels.TodosChannel;",
    "import channels.TodosChannel.TodoBroadcast;",
    "import channels.TodosChannel.TodoSubscriptionParams;",
    "import rails.test.ChannelTestCase;",
  ];
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidChannelTestStubValueMain.hx"), [
    ...commonImports,
    "import channels.ApplicationCableConnection;",
    "@:railsChannelTest(channels.TodosChannel)",
    "@:railsTest(\"channels/invalid_stub_value_test\")",
    "class WrongStubValueTest extends ChannelTestCase<TodoSubscriptionParams, TodoBroadcast> {",
    "\t@:test public function fails():Void {",
    "\t\tstubConnection(ApplicationCableConnection.currentUser, \"not a user\");",
    "\t}",
    "}",
    "class InvalidChannelTestStubValueMain {",
    "\tstatic function main():Void { var owner:Class<WrongStubValueTest> = null; }",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidChannelTestContractMain.hx"), [
    ...commonImports,
    "@:railsChannelTest(channels.TodosChannel)",
    "@:railsTest(\"channels/invalid_contract_test\")",
    "class WrongContractTest extends ChannelTestCase<{var wrong:Int;}, TodoBroadcast> {",
    "\t@:test public function fails():Void {}",
    "}",
    "class InvalidChannelTestContractMain {",
    "\tstatic function main():Void { var owner:Class<WrongContractTest> = null; }",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidChannelTestOwnerMain.hx"), [
    ...commonImports,
    "class NotAChannel {}",
    "@:railsChannelTest(InvalidChannelTestOwnerMain.NotAChannel)",
    "@:railsTest(\"channels/invalid_owner_test\")",
    "class WrongOwnerTest extends ChannelTestCase<TodoSubscriptionParams, TodoBroadcast> {",
    "\t@:test public function fails():Void {}",
    "}",
    "class InvalidChannelTestOwnerMain {",
    "\tstatic function main():Void { var owner:Class<WrongOwnerTest> = null; }",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidChannelTestRspecMain.hx"), [
    ...commonImports,
    "@:railsChannelTest(channels.TodosChannel)",
    "@:railsTestAdapter(\"rails.rspec\")",
    "@:railsTest(\"channels/invalid_channel_spec\")",
    "class WrongAdapterTest extends ChannelTestCase<TodoSubscriptionParams, TodoBroadcast> {",
    "\t@:test public function fails():Void {}",
    "}",
    "class InvalidChannelTestRspecMain {",
    "\tstatic function main():Void { var owner:Class<WrongAdapterTest> = null; }",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidConnectionTestOwnerMain.hx"), [
    "import rails.test.ConnectionTestCase;",
    "class NotAConnection {}",
    "@:railsConnectionTest(InvalidConnectionTestOwnerMain.NotAConnection)",
    "@:railsTest(\"channels/invalid_connection_owner_test\")",
    "class WrongConnectionOwnerTest extends ConnectionTestCase {",
    "\t@:test public function fails():Void {}",
    "}",
    "class InvalidConnectionTestOwnerMain {",
    "\tstatic function main():Void { var owner:Class<WrongConnectionOwnerTest> = null; }",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidConnectionTestRspecMain.hx"), [
    "import rails.test.ConnectionTestCase;",
    "@:railsConnectionTest(channels.ApplicationCableConnection)",
    "@:railsTestAdapter(\"rails.rspec\")",
    "@:railsTest(\"channels/invalid_connection_spec\")",
    "class WrongConnectionAdapterTest extends ConnectionTestCase {",
    "\t@:test public function fails():Void {}",
    "}",
    "class InvalidConnectionTestRspecMain {",
    "\tstatic function main():Void { var owner:Class<WrongConnectionAdapterTest> = null; }",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidChannelTestSourceDir, "InvalidConnectionTestValueMain.hx"), [
    "import channels.ApplicationCableConnection;",
    "import rails.test.ConnectionTestCase;",
    "@:railsConnectionTest(channels.ApplicationCableConnection)",
    "@:railsTest(\"channels/invalid_connection_value_test\")",
    "class WrongConnectionValueTest extends ConnectionTestCase {",
    "\t@:test public function fails():Void {",
    "\t\tconnectWithParam(ApplicationCableConnection.authToken, 42);",
    "\t}",
    "}",
    "class InvalidConnectionTestValueMain {",
    "\tstatic function main():Void { var owner:Class<WrongConnectionValueTest> = null; }",
    "}",
    "",
  ].join("\n"));
}

function materializeRuntimeRailsApp() {
  mkdirSync(runtimeAppDir, { recursive: true });
  copyTree(join(outputDir, "app"), join(runtimeAppDir, "app"));
  copyTree(join(callbacksOutputDir, "app"), join(runtimeAppDir, "app"));
  copyPrivateStateArtifacts("channel", privateStateOutputDir, runtimeAppDir);
  copyPrivateStateArtifacts("connection", privateStateOutputDir, runtimeAppDir, () => "test/support/tally_connection.rb");
  copyPrivateStateArtifacts("connection", privateMembersOutputDir, runtimeAppDir, () => "test/support/tally_connection_private_members.rb");
  copyTree(join(outputDir, "test", "generated"), join(runtimeAppDir, "test", "generated"));

  writeFile("Gemfile", `source "https://rubygems.org"

gem "rails", "8.1.4.1"
`);

  writeFile("config/application.rb", `require "rails"
require "action_cable/engine"

module HXRubyActionCable
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
  end
end
`);

  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  // \`bundle exec rails test\` finds the app through bin/rails. Without the
  // file the command prints the \`rails new\` usage text, exits with 0, and
  // runs no test.
  writeRailsCommandFiles(runtimeAppDir);

  // The adapter that Rails writes for the test environment. The broadcast
  // assertions (ActionCable::TestHelper) need it.
  writeFile("config/cable.yml", `test:
  adapter: test
`);

  writeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "action_cable/channel/test_case"
require "action_cable/connection/test_case"
`);

  writeFile("test/channels/todos_channel_test.rb", `require "test_helper"
require Rails.root.join("app/channels/application_cable/connection")
require Rails.root.join("app/channels/todos_channel")

class TodosChannelTest < ActionCable::Channel::TestCase
  tests TodosChannel

  # The generated channel reads the connection identifier current_user.
  setup do
    stub_connection current_user: {"id" => 42}
  end

  test "subscribes to the typed stream" do
    subscribe list_id: "open"

    assert subscription.confirmed?
    assert_has_stream "todos:open"
  end

  test "uses Rails connection stubs for identifier-backed channels" do
    subscribe list_id: "open"

    assert_equal({"id" => 42}, connection.current_user)
    assert_includes connection.identifiers, :current_user
    assert_has_stream "todos:open"
  end

  test "rejects typed subscription params through Rails rejection semantics" do
    subscribe list_id: "reject"

    assert subscription.rejected?
    assert_no_streams
  end

  test "unsubscribe clears typed streams through Rails lifecycle" do
    subscribe list_id: "open"
    assert_has_stream "todos:open"

    unsubscribe

    assert_no_streams
  end

  test "performs typed ping action and transmits payload" do
    subscribe list_id: "open"

    perform :ping

    assert_equal({"title" => "pong", "completed" => false}, transmissions.last)
  end

  # The private Haxe helper reply is a private Ruby method, so it is not in the
  # action list and ActionCable refuses a client perform of it ("Unable to
  # process"). As a public method it would transmit the client's payload.
  test "refuses a client perform of a private Haxe helper" do
    subscribe list_id: "open"

    assert_includes TodosChannel.action_methods, "ping"
    assert_not_includes TodosChannel.action_methods, "reply"

    perform :reply, title: "forged", completed: true

    assert_empty transmissions
  end

  # ActionCable calls subscribed and unsubscribed without a receiver. They are
  # public in Haxe and private in Ruby (haxe_ruby-fj0j.42), so they are not in
  # the action list. As public methods a client could perform unsubscribed to
  # stop its streams while it stays subscribed, or subscribed to run the
  # subscription code again. ActionCable instruments only the actions it runs.
  test "refuses a client perform of the lifecycle callbacks" do
    subscribe list_id: "open"

    assert_equal ["ping"], TodosChannel.action_methods.to_a

    performed = []
    record = ->(*, payload) { performed << payload[:action].to_s }
    ActiveSupport::Notifications.subscribed(record, "perform_action.action_cable") do
      perform :unsubscribed
      perform :subscribed
      perform :ping
    end

    assert_equal ["ping"], performed
    assert subscription.confirmed?
    assert_has_stream "todos:open"
    assert_equal 1, subscription.streams.size
  end

  test "broadcasts typed payload to stream" do
    assert_broadcast_on("todos:open", {"title" => "Typed cable payload", "completed" => false}) do
      TodosChannel.announce("open", "Typed cable payload")
    end
  end
end
`);

  // The rails_channel_callbacks fixture: the lifecycle callbacks still run
  // when Rails subscribes and unsubscribes, a client cannot perform them, and
  // the Haxe call on another receiver reaches the private method.
  writeFile("test/channels/presence_channel_test.rb", `require "test_helper"
require Rails.root.join("app/channels/application_channel")
require Rails.root.join("app/channels/presence_channel")

class PresenceChannelTest < ActionCable::Channel::TestCase
  tests PresenceChannel

  test "runs the private lifecycle callbacks for Rails only" do
    subscribe

    assert subscription.confirmed?
    assert_has_stream "presence"
    assert_equal [{"event" => "joined"}], transmissions
    assert_equal ["appear"], PresenceChannel.action_methods.to_a

    perform :subscribed
    perform :unsubscribed
    perform :appear

    assert_equal [{"event" => "joined"}, {"event" => "appeared"}], transmissions
    assert_has_stream "presence"

    unsubscribe

    assert_no_streams
  end

  test "a Haxe call on another receiver reaches the private subscribed" do
    subscribe

    PresenceChannel.replay(subscription)

    assert_equal [{"event" => "joined"}, {"event" => "joined"}], transmissions
    assert_raises(NoMethodError) { subscription.subscribed }
  end
end
`);

  // The parent of RoomPresenceChannel is a channel, and the parent of
  // PresenceChannel is a class without @:railsChannel.
  writeFile("test/channels/room_presence_channel_test.rb", `require "test_helper"
require Rails.root.join("app/channels/application_channel")
require Rails.root.join("app/channels/presence_channel")
require Rails.root.join("app/channels/room_presence_channel")

class RoomPresenceChannelTest < ActionCable::Channel::TestCase
  tests RoomPresenceChannel

  test "a channel runs the methods of its Haxe parents" do
    subscribe

    assert_equal [{"event" => "joined"}, {"event" => "room"}], transmissions
    assert_equal ["appear"], RoomPresenceChannel.action_methods.to_a

    perform :appear
    assert_equal({"event" => "appeared"}, transmissions.last)
  end
end
`);

  // The rails_private_state fixture (haxe_ruby-fj0j.43): the accessors of a
  // private Haxe variable are private Ruby methods. Earlier releases declared
  // them public, so ActionCable listed count and count= as actions, and a
  // client perform("count=", ...) replaced the value with the client's data
  // Hash, after which the next bump raised NoMethodError.
  writeFile("test/channels/tally_channel_test.rb", `require "test_helper"
require Rails.root.join("app/channels/tally_channel")

class TallyChannelTest < ActionCable::Channel::TestCase
  tests TallyChannel

  test "a client cannot perform the accessors of a private variable" do
    subscribe

    # total is public in Haxe with a private writer: its reader stays public.
    assert_equal %w[bump total], TallyChannel.action_methods.to_a.sort
    perform :bump
    assert_equal({"count" => 1, "total" => 1}, transmissions.last)

    performed = []
    record = ->(*, payload) { performed << payload[:action].to_s }
    ActiveSupport::Notifications.subscribed(record, "perform_action.action_cable") do
      perform :"count=", count: 1000
      perform :count
      perform :"total=", total: 1000
      perform :bump
    end

    assert_equal ["bump"], performed
    assert_equal({"count" => 2, "total" => 2}, transmissions.last)
    assert_equal 2, subscription.instance_variable_get(:@count)
  end

  test "Haxe code reaches the variable on another channel object" do
    subscribe
    perform :bump
    other = TallyChannel.new(connection, "other", {})

    assert TallyChannel.copy_count(subscription, other)
    assert_equal 1, other.instance_variable_get(:@count)
    assert_equal 1, subscription.total
    assert_raises(NoMethodError) { subscription.count }
    assert_raises(NoMethodError) { subscription.total = 5 }
  end
end
`);

  // RailsHx emits every cable connection as ApplicationCable::Connection, the
  // constant of the example's connection, so the tests evaluate the fixture's
  // connection inside a module of their own. ActionCable runs no connection
  // method by name for a client, so by default the connection keeps the
  // public accessors of earlier releases (1.x); under
  // -D reflaxe_ruby_private_members they are private. connect sets and reads
  // the variable on self in both forms.
  writeFile("test/channels/tally_connection_test.rb", `require "test_helper"

module TallyCable
  source = Rails.root.join("test/support/tally_connection.rb")
  module_eval(File.read(source), source.to_s)
end

module TallyCablePrivateMembers
  source = Rails.root.join("test/support/tally_connection_private_members.rb")
  module_eval(File.read(source), source.to_s)
end

class TallyConnectionTest < ActionCable::Connection::TestCase
  tests TallyCable::ApplicationCable::Connection

  test "by default connect uses the variable and its accessors stay public" do
    connect params: {token: "abc"}

    assert_equal "tally:abc", connection.current_tally
    assert_equal "abc", connection.token
    assert_includes connection.class.public_instance_methods(false), :token=
    assert_reject_connection { connect params: {token: "reject"} }
  end
end

class TallyConnectionPrivateMembersTest < ActionCable::Connection::TestCase
  tests TallyCablePrivateMembers::ApplicationCable::Connection

  test "under the opt-in define connect uses the private variable on self" do
    connect params: {token: "abc"}

    assert_equal "tally:abc", connection.current_tally
    assert_equal "abc", connection.instance_variable_get(:@token)
    assert_raises(NoMethodError) { connection.token }
    assert_reject_connection { connect params: {token: "reject"} }
  end

  test "under the opt-in define the accessors are private" do
    connection_class = TallyCablePrivateMembers::ApplicationCable::Connection

    assert_includes connection_class.public_instance_methods(false), :connect
    assert_not_includes connection_class.public_instance_methods(false), :token
    assert_not_includes connection_class.public_instance_methods(false), :token=
    assert_includes connection_class.private_instance_methods(false), :token=
  end
end
`);
}

function syntaxCheck(relativeFiles) {
  for (const relativeFile of relativeFiles) {
    run("ruby", ["-c", join(runtimeAppDir, relativeFile)]);
  }
}

function copyTree(source, target) {
  mkdirSync(target, { recursive: true });
  for (const entry of readdirSync(source, { withFileTypes: true })) {
    const sourcePath = join(source, entry.name);
    const targetPath = join(target, entry.name);
    if (entry.isDirectory()) {
      copyTree(sourcePath, targetPath);
    } else if (entry.isFile()) {
      mkdirSync(dirname(targetPath), { recursive: true });
      copyFileSync(sourcePath, targetPath);
    }
  }
}

function writeFile(relativePath, content) {
  const fullPath = join(runtimeAppDir, relativePath);
  mkdirSync(dirname(fullPath), { recursive: true });
  writeFileSync(fullPath, content);
}

function stage(name, callback) {
  currentStage = name;
  process.stdout.write(`[action-cable] stage: ${name}\n`);
  return callback();
}

function assertRuntimeRubySupportsRails() {
  const rubyVersion = run("ruby", ["-e", "print RUBY_VERSION"], { allowFailure: true }).stdout.trim();
  if (!rubyAtLeast(rubyVersion, "3.3.0")) {
    console.error(`[action-cable] REQUIRE_RAILS=1 requires Ruby >= 3.3.0 for the supported RailsHx runtime; current ruby is ${rubyVersion || "unknown"}.`);
    console.error("[action-cable] Activate the repo .ruby-version Ruby before running npm run test:action-cable with REQUIRE_RAILS=1.");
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
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stderr.write(`[action-cable] failed during ${currentStage}: ${command} ${args.join(" ")}\n`);
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function fail(message) {
  console.error(`[action-cable] ERROR: ${message}`);
  process.exit(1);
}

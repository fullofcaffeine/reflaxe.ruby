#!/usr/bin/env node

const {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./lib/rails-test-evidence");
const { expectArtifactConstructorRules } = require("./lib/rails-artifact-constructors");
const { expectUserCodeErrors, userCodeModels, wrongColumn } = require("./lib/user-code-errors");
const { compilePrivateStateFixture, copyPrivateStateArtifacts, expectPublicWriterRule } = require("./lib/rails-private-state");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "action_controller_params");
const runtimeAppDir = join(root, "test", ".generated", "action_controller_params_rails");
const invalidSourceDir = join(root, "test", ".generated", "action_controller_params_invalid_src");
const invalidOutputDir = join(root, "test", ".generated", "action_controller_params_invalid_out");
// test/fixtures/rails_private_actions: a controller whose private Haxe methods
// are reached from receivers other than `self` (haxe_ruby-fj0j.41). The
// snapshots pin its Ruby; the runtime app below runs it in Rails.
const privateActionsOutputDir = join(root, "test", ".generated", "action_controller_params_private_actions");
// test/fixtures/rails_private_state: a controller whose private Haxe variable
// has private Ruby accessors (haxe_ruby-fj0j.43).
const privateStateOutputDir = join(root, "test", ".generated", "action_controller_params_private_state");
// test/fixtures/rails_low_level_controller: the calls that take String names,
// which the example does not show.
const lowLevelOutputDir = join(root, "test", ".generated", "action_controller_params_low_level");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";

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

rmSync(outputDir, { force: true, recursive: true });
rmSync(invalidSourceDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });

if (!compileWithFirstAvailableReflaxe()) {
  console.error("Unable to compile action_controller_params through Reflaxe.");
  process.exit(1);
}

for (const file of [
  "app/controllers/todos_controller.rb",
  "app/lib/railshx/generated/main.rb",
  "app/lib/railshx/runtime/hxruby/core.rb",
  "run.rb",
  "test/generated/controllers/status_assertion_haxe_test.rb",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    console.error(`Expected ActionController output file missing: ${fullPath}`);
    process.exit(1);
  }
}

for (const legacyFile of [
  "app/haxe_gen/controllers/todos_controller.rb",
  "app/haxe_gen/main.rb",
  "config/initializers/hxruby_autoload.rb",
]) {
  const fullPath = join(outputDir, legacyFile);
  if (existsSync(fullPath)) {
    console.error(`ActionController smoke should not emit legacy haxe_gen/autoload file: ${fullPath}`);
    process.exit(1);
  }
}

const controllerRuby = readFileSync(join(outputDir, "app", "controllers", "todos_controller.rb"), "utf8");
for (const expected of [
  /require "action_controller\/railtie"/,
  /class TodosController < ApplicationController/,
  /protect_from_forgery with: :exception, prepend: true, except: \[:index\]/,
  /before_action :authenticate_user, only: \[:create\]/,
  /after_action :audit_response, only: \[:create\]/,
  /before_action :load_tenant, except: \[:index\]/,
  /skip_before_action :load_tenant, only: \[:runtime_ok\]/,
  /rescue_from ActiveRecord::RecordNotFound, with: :not_found/,
  /rescue_from ActionController::InvalidAuthenticityToken, with: :csrf_failure/,
  /def authenticate_user\(\)/,
  /def audit_response\(\)/,
  /def load_tenant\(\)/,
  /def not_found\(e(?:__hx\d+)?\)/,
  /def csrf_failure\(e(?:__hx\d+)?\)/,
  /self\.render\(plain: "Invalid CSRF token", status: :forbidden\)/,
  /attrs(?:__hx\d+)? = self\.params\(\)\.require\("todo"\)\.permit\(\[:title, :is_completed, \{metadata: \[:source, :priority\]\}, \{tags: \[\]\}\]\)/,
  /request_method(?:__hx\d+)? = self\.request\(\)\.request_method\(\)/,
  /request_path(?:__hx\d+)? = self\.request\(\)\.path\(\)/,
  /request_format(?:__hx\d+)? = self\.request\(\)\.format\(\)/,
  /wants_json(?:__hx\d+)? = request_format(?:__hx\d+)?\.json\?\(\)/,
  /request_format_name(?:__hx\d+)? = request_format(?:__hx\d+)?\.to_s\(\)/,
  /accepted_formats(?:__hx\d+)? = self\.request\(\)\.accepts\(\)/,
  /request_formats(?:__hx\d+)? = self\.request\(\)\.formats\(\)/,
  /preferred_format(?:__hx\d+)? = self\.request\(\)\.negotiate_mime\(\[Mime\[:html\], Mime\[:json\]\]\)/,
  /preferred_format_name(?:__hx\d+)? = \(\(preferred_format(?:__hx\d+)? == nil\) \? "" : preferred_format(?:__hx\d+)?\.to_s\(\)\)/,
  /content_mime_type(?:__hx\d+)? = self\.request\(\)\.content_mime_type\(\)/,
  /request_media_type(?:__hx\d+)? = self\.request\(\)\.media_type\(\)/,
  // Native Ruby writers are assignments in source, so keep the snapshot shaped
  // like hand-written Ruby instead of exposing the parser-level `variant=(...)` call.
  /self\.request\(\)\.variant = \[:phone, :tablet\]/,
  /request_variant(?:__hx\d+)? = self\.request\(\)\.variant\(\)/,
  /wants_phone_variant(?:__hx\d+)? = request_variant(?:__hx\d+)?\.phone\?\(\)/,
  /request_variant_name(?:__hx\d+)? = request_variant(?:__hx\d+)?\.to_s\(\)/,
  /current_status(?:__hx\d+)? = self\.response\(\)\.status\(\)/,
  /self\.fresh_when\(etag: "todos-create"\)/,
  /cache_is_stale(?:__hx\d+)? = self\.stale\?\(weak_etag: "todos-create", template: "controllers\/todos\/create"\)/,
  /self\.flash\(\)\[:notice\] = "Todo queued"/,
  /visits(?:__hx\d+)? = self\.session\(\)\[:visit_count\]/,
  /self\.session\(\)\[:visit_count\] = count(?:__hx\d+)?/,
  /self\.session\(\)\.delete\(:visit_count\)/,
  /self\.cookies\(\)\[:todo_filter\] = "open"/,
  /self\.cookies\(\)\.delete\(:stale_filter\)/,
  /self\.respond_to do \|format(?:__hx\d+)?\|/,
  /format(?:__hx\d+)?\.html \{ self\.redirect_to\(self\.todos_path\(\)\) \}/,
  /format(?:__hx\d+)?\.json \{ self\.render\(json: attrs(?:__hx\d+)?, status: :created\) \}/,
  /self\.send_file\("\/tmp\/todos\.csv", filename: "todos\.csv", type: "text\/csv", disposition: "attachment", status: :ok\)/,
  /self\.send_data\("title,is_completed\\nShip,true\\n", filename: "todos\.csv", type: "text\/csv", disposition: "inline", status: :ok\)/,
  /self\.head\(:no_content\)/,
  /def runtime_ok\(\)/,
  /self\.render\(plain: "runtime ok", status: :ok\)/,
  /def runtime_named_status\(\)/,
  /status_name(?:__hx\d+)? = "ok"/,
  // A runtime status name must become a Symbol: Rails reads a String status
  // through String#to_i, and "ok" then answers with the HTTP status 0.
  /self\.render\(plain: "runtime named status", status: status_name(?:__hx\d+)?\.to_sym\(\)\)/,
  // The same rule for redirect_to and head: a Status from a method parameter
  // or from Status.named(runtimeName) is a String, and must reach Rails as a Symbol.
  /self\.redirect_with_status\("see_other"\)/,
  /def redirect_with_status\(status\)\n\s+self\.redirect_to\(self\.runtime_path\(\), status: status\.to_sym\(\)\)/,
  /def head_with_status\(status\)\n\s+self\.head\(status\.to_sym\(\)\)/,
  /self\.head\(status_name(?:__hx\d+)?\.to_sym\(\)\)/,
]) {
  if (!expected.test(controllerRuby)) {
    console.error(`ActionController output missing expected line: ${expected}`);
    process.exit(1);
  }
}

// A runtime Status in an assertion follows the same rule as render, redirect_to
// and head. `assert_response "accepted"` raises `ArgumentError: Invalid response
// code: accepted`, so the Haxe-authored request test must pass a Symbol.
const statusAssertionRuby = readFileSync(join(outputDir, "test", "generated", "controllers", "status_assertion_haxe_test.rb"), "utf8");
for (const expected of [
  /class StatusAssertionHaxeTest < ActionDispatch::IntegrationTest/,
  /status_name(?:__hx\d+)? = "accepted"\n\s+get\(self\.runtime_head_named_status_path\(\)\)\n\s+assert_response\(status_name(?:__hx\d+)?\.to_sym\(\)\)/,
  /expect_status(?:__hx\d+)? = ->\(status\) \{ assert_response\(status\.to_sym\(\)\) \}/,
  /get\(self\.runtime_path\(\)\)\n\s+assert_response\(:ok\)/,
]) {
  if (!expected.test(statusAssertionRuby)) {
    console.error(`Haxe-authored status assertion test missing expected line: ${expected}`);
    process.exit(1);
  }
}
if (/assert_response\(begin/.test(statusAssertionRuby)) {
  console.error("assert_response received the String carrier of a runtime Status instead of a Symbol");
  process.exit(1);
}

if (/gthis(?:__hx\d+)?/.test(controllerRuby)) {
  console.error("action_controller_params output should use Ruby self directly instead of a generated gthis alias");
  process.exit(1);
}

writeInvalidFixtures();
const invalidRender = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRenderMain",
  allowFailure: true,
});
if (invalidRender == null || invalidRender.status === 0) {
  console.error("Expected invalid ActionController render options compile to fail.");
  process.exit(1);
}
if (!/Status|RenderOptions|Cannot unify|String should be rails\.action_controller\.Status/.test(invalidRender.stderr + invalidRender.stdout)) {
  process.stdout.write(invalidRender.stdout);
  process.stderr.write(invalidRender.stderr);
  console.error("Invalid ActionController render options failed for an unexpected reason.");
  process.exit(1);
}

const invalidRedirect = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRedirectMain",
  allowFailure: true,
});
if (invalidRedirect == null || invalidRedirect.status === 0) {
  console.error("Expected invalid ActionController redirect options compile to fail.");
  process.exit(1);
}
if (!/Status|RedirectOptions|Cannot unify|String should be rails\.action_controller\.Status/.test(invalidRedirect.stderr + invalidRedirect.stdout)) {
  process.stdout.write(invalidRedirect.stdout);
  process.stderr.write(invalidRedirect.stderr);
  console.error("Invalid ActionController redirect options failed for an unexpected reason.");
  process.exit(1);
}

const invalidSend = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidSendMain",
  allowFailure: true,
});
if (invalidSend == null || invalidSend.status === 0) {
  console.error("Expected invalid ActionController send options compile to fail.");
  process.exit(1);
}
if (!/Status|SendOptions|Cannot unify|String should be rails\.action_controller\.Status/.test(invalidSend.stderr + invalidSend.stdout)) {
  process.stdout.write(invalidSend.stdout);
  process.stderr.write(invalidSend.stderr);
  console.error("Invalid ActionController send options failed for an unexpected reason.");
  process.exit(1);
}

const invalidFreshness = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidFreshnessMain",
  allowFailure: true,
});
if (invalidFreshness == null || invalidFreshness.status === 0) {
  console.error("Expected invalid ActionController freshness options compile to fail.");
  process.exit(1);
}
if (!/FreshnessOptions|String|Int should be String|Cannot unify/.test(invalidFreshness.stderr + invalidFreshness.stdout)) {
  process.stdout.write(invalidFreshness.stdout);
  process.stderr.write(invalidFreshness.stderr);
  console.error("Invalid ActionController freshness options failed for an unexpected reason.");
  process.exit(1);
}

const invalidResponder = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidResponderMain",
  allowFailure: true,
});
if (invalidResponder == null || invalidResponder.status === 0) {
  console.error("Expected invalid ActionController responder block compile to fail.");
  process.exit(1);
}
if (!/Void -> Void|Responder|String should be/.test(invalidResponder.stderr + invalidResponder.stdout)) {
  process.stdout.write(invalidResponder.stdout);
  process.stderr.write(invalidResponder.stderr);
  console.error("Invalid ActionController responder block failed for an unexpected reason.");
  process.exit(1);
}

const invalidRequestFormat = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRequestFormatMain",
  allowFailure: true,
});
if (invalidRequestFormat == null || invalidRequestFormat.status === 0) {
  console.error("Expected invalid ActionController request format compile to fail.");
  process.exit(1);
}

const invalidRequestVariant = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRequestVariantMain",
  allowFailure: true,
});
if (invalidRequestVariant == null || invalidRequestVariant.status === 0) {
  console.error("Expected invalid ActionController request variant compile to fail.");
  process.exit(1);
}

const invalidRequestFormats = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRequestFormatsMain",
  allowFailure: true,
});
if (invalidRequestFormats == null || invalidRequestFormats.status === 0) {
  console.error("Expected invalid ActionController request formats compile to fail.");
  process.exit(1);
}

// Code of the user that the macros of a controller type: callback bodies, the
// locals of a render, params fields, and the model of a request test.
const userCodeFile = "controllers/EntriesController.hx";
expectUserCodeErrors({
  label: "action_controller_params",
  dir: join(root, "test", ".generated", "action_controller_params_user_code"),
  sources: {
    ...userCodeModels,
    "UserCodeMain.hx": ["class UserCodeMain {", "\tstatic function main():Void { var used:Class<controllers.EntriesController> = null; }", "}"],
    [userCodeFile]: [
      "package controllers;",
      "import models.Entry;",
      "import rails.action_view.Template;",
      "import rails.macros.ControllerDsl.*;",
      "import rails.macros.ParamsMacro;",
      "import rails.macros.ViewMacro;",
      "import rails.test.RequestParams;",
      "import views.EntryView;",
      "@:railsController",
      "class EntriesController extends rails.action_controller.Base {",
      "\tstatic final lifecycle = {",
      "\t\tbeforeAction(load);",
      '\t\trescueFromNamed("StandardError", report);',
      "\t};",
      '\tfunction load():Void { Entry.where({inFilter: "x"}); }',
      '\tfunction report(error:ruby.StandardError):Void { Entry.where({inRescue: "x"}); }',
      "\tpublic function index():Void {",
      '\t\tViewMacro.renderTemplate(this, Template.of(EntryView), {name: Entry.where({inLocals: "x"}).first().title});',
      "\t}",
      "\tpublic function show():Void {",
      "\t\tViewMacro.renderTemplate(this, Template.of(EntryView), {name: label()});",
      "\t}",
      '\tfunction label():String { return Entry.where({inHelper: "x"}).first().title; }',
      "\tpublic function create():Void {",
      "\t\tParamsMacro.requirePermit(params(), Entrie.railsParamKey, [Entry.f.title]);",
      "\t}",
      "\tpublic function update():Void {",
      "\t\tParamsMacro.requirePermit(params(), Entry.railsParamKey, [Entry.f.titel]);",
      "\t}",
      "\tpublic function request():Void {",
      '\t\tRequestParams.model(Entri.railsParamKey, {title: "x"});',
      "\t}",
      "}",
    ],
  },
  expected: [
    wrongColumn(userCodeFile, "inFilter"),
    wrongColumn(userCodeFile, "inRescue"),
    wrongColumn(userCodeFile, "inLocals"),
    wrongColumn(userCodeFile, "inHelper"),
    { file: userCodeFile, at: "Entrie.railsParamKey", message: "Type not found : Entrie" },
    { file: userCodeFile, at: "titel]", message: "has no field titel" },
    { file: userCodeFile, at: "Entri.railsParamKey", message: "Type not found : Entri" },
  ],
  forbidden: ["must belong to the same model"],
  compile: (classPath) => compileWithFirstAvailableReflaxe({ outputDir: invalidOutputDir, classPath, main: "UserCodeMain", allowFailure: true }),
});

const invalidRequestAccepts = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRequestAcceptsMain",
  allowFailure: true,
});
if (invalidRequestAccepts == null || invalidRequestAccepts.status === 0) {
  console.error("Expected invalid ActionController request accepts compile to fail.");
  process.exit(1);
}

const invalidRequestNegotiateMime = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRequestNegotiateMimeMain",
  allowFailure: true,
});
if (invalidRequestNegotiateMime == null || invalidRequestNegotiateMime.status === 0) {
  console.error("Expected invalid ActionController request negotiate_mime compile to fail.");
  process.exit(1);
}

const invalidRequestSetVariant = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidRequestSetVariantMain",
  allowFailure: true,
});
if (invalidRequestSetVariant == null || invalidRequestSetVariant.status === 0) {
  console.error("Expected invalid ActionController request set variant compile to fail.");
  process.exit(1);
}

const invalidLifecycleMissing = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidLifecycleMissingMain",
  allowFailure: true,
});
if (invalidLifecycleMissing == null || invalidLifecycleMissing.status === 0) {
  console.error("Expected missing ActionController lifecycle compile to fail.");
  process.exit(1);
}
if (!/must declare `static final lifecycle/.test(invalidLifecycleMissing.stderr + invalidLifecycleMissing.stdout)) {
  process.stdout.write(invalidLifecycleMissing.stdout);
  process.stderr.write(invalidLifecycleMissing.stderr);
  console.error("Missing ActionController lifecycle failed for an unexpected reason.");
  process.exit(1);
}

const invalidLifecycleHandler = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidLifecycleHandlerMain",
  allowFailure: true,
});
if (invalidLifecycleHandler == null || invalidLifecycleHandler.status === 0) {
  console.error("Expected invalid ActionController lifecycle handler compile to fail.");
  process.exit(1);
}
if (!/missing controller method|before_action references/.test(invalidLifecycleHandler.stderr + invalidLifecycleHandler.stdout)) {
  process.stdout.write(invalidLifecycleHandler.stdout);
  process.stderr.write(invalidLifecycleHandler.stderr);
  console.error("Invalid ActionController lifecycle handler failed for an unexpected reason.");
  process.exit(1);
}

const invalidLifecycleAction = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidLifecycleActionMain",
  allowFailure: true,
});
if (invalidLifecycleAction == null || invalidLifecycleAction.status === 0) {
  console.error("Expected invalid ActionController lifecycle action compile to fail.");
  process.exit(1);
}
if (!/missing controller action/.test(invalidLifecycleAction.stderr + invalidLifecycleAction.stdout)) {
  process.stdout.write(invalidLifecycleAction.stdout);
  process.stderr.write(invalidLifecycleAction.stderr);
  console.error("Invalid ActionController lifecycle action failed for an unexpected reason.");
  process.exit(1);
}

// Rails runs only public instance methods as actions, and the compiler emits a
// private Haxe method as a private Ruby method, so an only/except option that
// names one never matches a request (RHX2024).
const invalidLifecyclePrivateAction = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidLifecyclePrivateActionMain",
  allowFailure: true,
});
if (invalidLifecyclePrivateAction == null || invalidLifecyclePrivateAction.status === 0) {
  console.error("Expected an ActionController lifecycle option naming a private method to fail.");
  process.exit(1);
}
if (!/\[RHX2024\] before_action only names PrivateLifecycleActionController\.loadTenant as a controller action, but the method is private\./.test(
  invalidLifecyclePrivateAction.stderr + invalidLifecyclePrivateAction.stdout,
)) {
  process.stdout.write(invalidLifecyclePrivateAction.stdout);
  process.stderr.write(invalidLifecyclePrivateAction.stderr);
  console.error("ActionController lifecycle option naming a private method failed for an unexpected reason.");
  process.exit(1);
}

const invalidSkipLifecycleHandler = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidSkipLifecycleHandlerMain",
  allowFailure: true,
});
if (invalidSkipLifecycleHandler == null || invalidSkipLifecycleHandler.status === 0) {
  console.error("Expected invalid ActionController skip lifecycle handler compile to fail.");
  process.exit(1);
}
if (!/missing controller method|skip_before_action references/.test(invalidSkipLifecycleHandler.stderr + invalidSkipLifecycleHandler.stdout)) {
  process.stdout.write(invalidSkipLifecycleHandler.stdout);
  process.stderr.write(invalidSkipLifecycleHandler.stderr);
  console.error("Invalid ActionController skip lifecycle handler failed for an unexpected reason.");
  process.exit(1);
}

const invalidLifecycleContents = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidLifecycleContentsMain",
  allowFailure: true,
});
if (invalidLifecycleContents == null || invalidLifecycleContents.status === 0) {
  console.error("Expected malformed ActionController lifecycle contents compile to fail.");
  process.exit(1);
}
if (!/lifecycle entries must be produced|lifecycle must be a Haxe block/.test(invalidLifecycleContents.stderr + invalidLifecycleContents.stdout)) {
  process.stdout.write(invalidLifecycleContents.stdout);
  process.stderr.write(invalidLifecycleContents.stderr);
  console.error("Malformed ActionController lifecycle contents failed for an unexpected reason.");
  process.exit(1);
}
const invalidForgeryProtection = compileWithFirstAvailableReflaxe({
  outputDir: invalidOutputDir,
  classPath: invalidSourceDir,
  main: "InvalidForgeryProtectionMain",
  allowFailure: true,
});
if (invalidForgeryProtection == null || invalidForgeryProtection.status === 0) {
  console.error("Expected invalid ActionController CSRF lifecycle options compile to fail.");
  process.exit(1);
}
if (!/protectFromForgery unsupported option|with expects a ForgeryProtectionStrategy/.test(invalidForgeryProtection.stderr + invalidForgeryProtection.stdout)) {
  process.stdout.write(invalidForgeryProtection.stdout);
  process.stderr.write(invalidForgeryProtection.stderr);
  console.error("Invalid ActionController CSRF lifecycle options failed for an unexpected reason.");
  process.exit(1);
}
if (!/RequestFormat|String|Cannot unify/.test(invalidRequestFormat.stderr + invalidRequestFormat.stdout)) {
  process.stdout.write(invalidRequestFormat.stdout);
  process.stderr.write(invalidRequestFormat.stderr);
  console.error("Invalid ActionController request format failed for an unexpected reason.");
  process.exit(1);
}
if (!/RequestVariant|String|Cannot unify/.test(invalidRequestVariant.stderr + invalidRequestVariant.stdout)) {
  process.stdout.write(invalidRequestVariant.stdout);
  process.stderr.write(invalidRequestVariant.stderr);
  console.error("Invalid ActionController request variant failed for an unexpected reason.");
  process.exit(1);
}
if (!/RequestFormat|String|Cannot unify/.test(invalidRequestNegotiateMime.stderr + invalidRequestNegotiateMime.stdout)) {
  process.stdout.write(invalidRequestNegotiateMime.stdout);
  process.stderr.write(invalidRequestNegotiateMime.stderr);
  console.error("Invalid ActionController request negotiate_mime failed for an unexpected reason.");
  process.exit(1);
}
if (!/RequestVariantToken|String|Cannot unify/.test(invalidRequestSetVariant.stderr + invalidRequestSetVariant.stdout)) {
  process.stdout.write(invalidRequestSetVariant.stdout);
  process.stderr.write(invalidRequestSetVariant.stderr);
  console.error("Invalid ActionController request set variant failed for an unexpected reason.");
  process.exit(1);
}

checkTypedRenderOptions();
checkTypedSessionKeys();
// A constructor of a controller that Rails creates itself never ran, so its code
// and an instance variable's initial value are refused (RHX2029,
// haxe_ruby-5ef1.48); a constructor that only calls super keeps its output.
expectArtifactConstructorRules("controller", { workRoot: invalidOutputDir, label: "action-controller-params" });

compileFixture("rails_private_actions", privateActionsOutputDir);
compileFixture("rails_low_level_controller", lowLevelOutputDir);
compilePrivateStateFixture(privateStateOutputDir, "action-controller-params");
// A public controller variable keeps its public accessor and warns (RHX2033).
expectPublicWriterRule("controller", { workRoot: invalidOutputDir, label: "action-controller-params" });
materializeRuntimeRailsApp();
syntaxCheckRuntimeRailsApp();
const bundleProbe = run("bundle", ["check"], { cwd: runtimeAppDir, allowFailure: true });
if (bundleProbe.status !== 0) {
  if (requireRails) {
    process.stdout.write("[action-controller-params] Rails bundle missing; running bundle install because REQUIRE_RAILS=1.\n");
    run("bundle", ["install"], { cwd: runtimeAppDir });
  } else {
    process.stdout.write("[action-controller-params] Rails bundle missing; skipped runtime Rails request pass.\n");
    process.stdout.write("[action-controller-params] Set REQUIRE_RAILS=1 to install app gems and make this lane mandatory.\n");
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
requireRailsRanTests({ label: "action-controller-params", appDir: runtimeAppDir, output: `${railsTests.stdout}${railsTests.stderr}` });

// The render option types replace `Dynamic` fields (haxe_ruby-fj0j.8). A
// snapshot cannot show what these cases prove: each accepted Rails shape still
// lowers to the same keyword argument, each shape Rails would reject is a Haxe
// compile error, and the forms that worked before (unchecked locals, markup
// as a Turbo Stream body) warn by default and fail under their strict defines.
function checkTypedRenderOptions() {
  const renderSourceDir = join(root, "test", ".generated", "action_controller_params_render_src");
  const renderOutputDir = join(root, "test", ".generated", "action_controller_params_render_out");
  rmSync(renderSourceDir, { force: true, recursive: true });
  mkdirSync(renderSourceDir, { recursive: true });
  const controllerMain = (name, imports, lines) => {
    writeFileSync(join(renderSourceDir, `${name}.hx`), [
      ...imports.map((path) => `import ${path};`),
      `class ${name} {`,
      "\tstatic function main():Void {",
      "\t\tvar controller = new controllers.TodosController();",
      ...lines.map((line) => `\t\t${line}`),
      "\t}",
      "}",
      "",
    ].join("\n"));
  };
  controllerMain("RenderOptionsMain", [
    "rails.action_controller.RenderLocals",
    "rails.action_controller.Status",
    "rails.action_view.Layout",
    "rails.turbo.StreamTarget",
    "rails.turbo.TurboStream",
    "rails.turbo.TurboStreams",
  ], [
    'controller.render({plain: "no layout", layout: false});',
    'controller.render({plain: "admin layout", layout: "admin"});',
    // A typed Layout is the plain layout name in Ruby (`Layout.named` is inline).
    'controller.render({plain: "typed layout", layout: Layout.named("admin")});',
    'controller.render({template: "todos/index", locals: RenderLocals.unchecked({todoCount: 1})});',
    "controller.render({json: [1, 2], status: Status.ok});",
    // An Array<Dynamic> that collected the Dynamic results of earlier releases.
    'var collected:Array<Dynamic> = [TurboStreams.remove(StreamTarget.named("todo_1"))];',
    "controller.render({turboStream: collected});",
    'controller.render({turboStream: TurboStream.unchecked("<turbo-stream action=\\"remove\\" target=\\"todo_2\\"></turbo-stream>")});',
  ]);
  controllerMain("RenderLocalsLegacyMain", [], ['controller.render({template: "todos/index", locals: {todoCount: 1}});']);
  controllerMain("InvalidRenderLayoutMain", [], ['controller.render({plain: "x", layout: 3});']);
  controllerMain("InvalidRenderLocalsMain", [], ['controller.render({template: "todos/index", locals: 3});']);
  controllerMain("RenderTurboStreamMarkupMain", [], ['controller.render({turboStream: "<turbo-stream action=\\"remove\\"></turbo-stream>"});']);

  const compileRender = (main, defines = []) => compileWithFirstAvailableReflaxe({
    outputDir: renderOutputDir,
    classPath: renderSourceDir,
    main,
    defines,
    allowFailure: true,
  });
  const valid = compileRender("RenderOptionsMain");
  const validOutput = `${valid.stdout}\n${valid.stderr}`;
  if (valid.status !== 0 || /Warning/.test(validOutput)) {
    process.stderr.write(validOutput);
    fail("Typed render options should compile without warnings.");
  }
  const validRuby = readFileSync(join(renderOutputDir, "app", "lib", "railshx", "generated", "render_options_main.rb"), "utf8");
  for (const expected of [
    'controller.render(plain: "no layout", layout: false)',
    'controller.render(plain: "admin layout", layout: "admin")',
    'controller.render(plain: "typed layout", layout: "admin")',
    'controller.render(template: "todos/index", locals: {todo_count: 1})',
    "controller.render(json: [1, 2], status: :ok)",
    "controller.render(turbo_stream: collected)",
    'controller.render(turbo_stream: "<turbo-stream action=\\"remove\\" target=\\"todo_2\\"></turbo-stream>")',
  ]) {
    if (!validRuby.includes(expected)) {
      process.stderr.write(validRuby);
      fail(`Typed render options changed the generated Ruby; missing: ${expected}`);
    }
  }

  const legacy = compileRender("RenderLocalsLegacyMain");
  const legacyOutput = `${legacy.stdout}\n${legacy.stderr}`;
  const legacyRuby = legacy.status === 0
    ? readFileSync(join(renderOutputDir, "app", "lib", "railshx", "generated", "render_locals_legacy_main.rb"), "utf8")
    : "";
  if (legacy.status !== 0
    || !/RenderLocalsLegacyMain\.hx:\d+: .*Warning : \(WDeprecated\) render\(\{locals: \.\.\.\}\) does not check the locals against a template/.test(legacyOutput)
    || !legacyRuby.includes('controller.render(template: "todos/index", locals: {todo_count: 1})')) {
    process.stderr.write(legacyOutput);
    fail("Hand-written render locals should still compile, with a deprecation warning and unchanged Ruby.");
  }
  const strict = compileRender("RenderLocalsLegacyMain", ["reflaxe_ruby_strict_render_locals"]);
  if (strict.status === 0 || !/\{ todoCount : Int \} should be Null<rails\.action_controller\.RenderLocals>/.test(strict.stdout + strict.stderr)) {
    process.stderr.write(`${strict.stdout}\n${strict.stderr}`);
    fail("-D reflaxe_ruby_strict_render_locals should reject hand-written render locals.");
  }

  // Markup in render({turboStream: ...}) rendered raw HTML in earlier
  // releases. It still compiles in major 1 with a deprecation warning that
  // names TurboStream.unchecked; -D reflaxe_ruby_strict_turbo_streams rejects it.
  const markup = compileRender("RenderTurboStreamMarkupMain");
  const markupOutput = `${markup.stdout}\n${markup.stderr}`;
  const markupRuby = markup.status === 0
    ? readFileSync(join(renderOutputDir, "app", "lib", "railshx", "generated", "render_turbo_stream_markup_main.rb"), "utf8")
    : "";
  if (markup.status !== 0
    || !/RenderTurboStreamMarkupMain\.hx:\d+: .*Warning : \(WDeprecated\) render\(\{turboStream: "\.\.\."\}\) sends hand-written markup .*TurboStream\.unchecked\(markup\)/.test(markupOutput)
    || !markupRuby.includes('controller.render(turbo_stream: "<turbo-stream action=\\"remove\\"></turbo-stream>")')) {
    process.stderr.write(markupOutput);
    fail("Markup in render({turboStream: ...}) should still compile, with a deprecation warning and unchanged Ruby.");
  }
  const strictMarkup = compileRender("RenderTurboStreamMarkupMain", ["reflaxe_ruby_strict_turbo_streams"]);
  if (strictMarkup.status === 0 || !/String should be Null<rails\.action_controller\.TurboStreamBody>/.test(strictMarkup.stdout + strictMarkup.stderr)) {
    process.stderr.write(`${strictMarkup.stdout}\n${strictMarkup.stderr}`);
    fail("-D reflaxe_ruby_strict_turbo_streams should reject markup in render({turboStream: ...}).");
  }

  // Rails rejects these at render time, so they stay compile errors.
  for (const negative of [
    { main: "InvalidRenderLayoutMain", pattern: /Int should be Null<rails\.action_controller\.RenderLayout>/ },
    { main: "InvalidRenderLocalsMain", pattern: /Int should be Null<rails\.action_controller\.RenderLocals>/ },
  ]) {
    const result = compileRender(negative.main);
    if (result.status === 0 || !negative.pattern.test(result.stdout + result.stderr)) {
      process.stderr.write(`${result.stdout}\n${result.stderr}`);
      fail(`${negative.main} should fail with ${negative.pattern}.`);
    }
  }
}

// The session store takes typed SessionKey keys (haxe_ruby-fj0j.39). A
// snapshot cannot show what these cases prove: a typed key emits the Rails
// symbol it names; the String keys of earlier releases still compile, with a
// deprecation warning and the Ruby they always produced; the strict define
// rejects them; and a value or a name that the Rails session would not keep
// is a compile error. The Rails runtime test below proves the round trip.
function checkTypedSessionKeys() {
  const sessionSourceDir = join(root, "test", ".generated", "action_controller_params_session_src");
  const sessionOutputDir = join(root, "test", ".generated", "action_controller_params_session_out");
  rmSync(sessionSourceDir, { force: true, recursive: true });
  mkdirSync(sessionSourceDir, { recursive: true });
  const controllerMain = (name, imports, lines) => {
    writeFileSync(join(sessionSourceDir, `${name}.hx`), [
      ...imports.map((path) => `import ${path};`),
      `class ${name} {`,
      "\tstatic function main():Void {",
      "\t\tvar controller = new controllers.TodosController();",
      ...lines.map((line) => `\t\t${line}`),
      "\t}",
      "}",
      "",
    ].join("\n"));
  };
  // A `static final` key, which the class keeps as a String; the session call
  // still reads its literal.
  writeFileSync(join(sessionSourceDir, "FinalSessionKeys.hx"), [
    "import rails.action_controller.SessionKey;",
    "",
    "class FinalSessionKeys {",
    '\tpublic static final userId = SessionKey.int("user_id");',
    "}",
    "",
  ].join("\n"));
  controllerMain("SessionKeysMain", ["controllers.TodoSession", "rails.action_controller.SessionKey"], [
    "controller.session().set(TodoSession.visitCount, 2);",
    "var visits:Null<Int> = controller.session().get(TodoSession.visitCount);",
    "var trail:Null<Array<Int>> = controller.session().delete(TodoSession.visitTrail);",
    "controller.session().set(FinalSessionKeys.userId, 7);",
    // A key that reaches the call through a parameter is its Rails name as a String.
    "function remember<T>(key:SessionKey<T>, value:T):Void {",
    "\tcontroller.session().set(key, value);",
    "}",
    'remember(TodoSession.lastPath, "/todos");',
  ]);
  controllerMain("SessionLegacyMain", ["rails.action_controller.KeyValueStore"], [
    'controller.session().set("lastTodoTitle", {title: "Ship"});',
    'var title:String = controller.session().get("lastTodoTitle");',
    'var count:Int = controller.session().get("visitCount");',
    'controller.session().delete("lastTodoTitle");',
    // The type that session() returned in earlier releases.
    "var store:KeyValueStore<Dynamic> = controller.session();",
  ]);
  controllerMain("InvalidSessionValueMain", ["controllers.TodoSession"], ['controller.session().set(TodoSession.visitCount, "1");']);
  controllerMain("InvalidSessionObjectMain", ["controllers.TodoSession"], ['controller.session().set(TodoSession.lastPath, {path: "/todos"});']);
  controllerMain("InvalidSessionNameCaseMain", ["rails.action_controller.SessionKey"], ['var key = SessionKey.int("visitCount");']);
  controllerMain("InvalidSessionNameLiteralMain", ["rails.action_controller.SessionKey"], ['var name = "visit_count";', "var key = SessionKey.int(name);"]);
  controllerMain("InvalidSessionNameOwnedMain", ["rails.action_controller.SessionKey"], ['var key = SessionKey.string("_csrf_token");']);

  const compileSession = (main, defines = []) => compileWithFirstAvailableReflaxe({
    outputDir: sessionOutputDir,
    classPath: sessionSourceDir,
    main,
    defines,
    allowFailure: true,
  });
  const generated = (file) => readFileSync(join(sessionOutputDir, "app", "lib", "railshx", "generated", file), "utf8");
  const typedRuby = [
    "controller.session()[:visit_count] = 2",
    "visits = controller.session()[:visit_count]",
    "trail = controller.session().delete(:visit_trail)",
    "controller.session()[:user_id] = 7",
    "controller.session()[key] = value",
    'remember.call("last_path", "/todos")',
  ];
  for (const defines of [[], ["reflaxe_ruby_strict_session_values"]]) {
    const typed = compileSession("SessionKeysMain", defines);
    const typedOutput = `${typed.stdout}\n${typed.stderr}`;
    if (typed.status !== 0 || /Warning/.test(typedOutput)) {
      process.stderr.write(typedOutput);
      fail(`Typed session keys should compile without warnings (defines: ${defines.join(", ") || "none"}).`);
    }
    const ruby = generated("session_keys_main.rb");
    for (const expected of typedRuby) {
      if (!ruby.includes(expected)) {
        process.stderr.write(ruby);
        fail(`Typed session keys should emit the Rails key; missing: ${expected}`);
      }
    }
  }

  // The String keys of earlier releases: same Ruby, one warning per call.
  const legacy = compileSession("SessionLegacyMain");
  const legacyOutput = `${legacy.stdout}\n${legacy.stderr}`;
  const legacyRuby = legacy.status === 0 ? generated("session_legacy_main.rb") : "";
  const legacyWarnings = legacyOutput.match(/SessionLegacyMain\.hx:\d+: [^\n]*Warning : \(WDeprecated\) session\(\)\.(get|set|delete)\("name"/g) ?? [];
  if (legacy.status !== 0 || legacyWarnings.length !== 4) {
    process.stderr.write(legacyOutput);
    fail(`String session keys should still compile, with one deprecation warning per call (found ${legacyWarnings.length}).`);
  }
  for (const expected of [
    'controller.session()[:last_todo_title] = {"title" => "Ship"}',
    "title = controller.session()[:last_todo_title]",
    "count = controller.session()[:visit_count]",
    "controller.session().delete(:last_todo_title)",
    "store = controller.session()",
  ]) {
    if (!legacyRuby.includes(expected)) {
      process.stderr.write(legacyRuby);
      fail(`String session keys changed the generated Ruby; missing: ${expected}`);
    }
  }
  const strict = compileSession("SessionLegacyMain", ["reflaxe_ruby_strict_session_values"]);
  const strictOutput = strict.stdout + strict.stderr;
  if (strict.status === 0
    || !/String should be rails\.action_controller\.SessionKey/.test(strictOutput)
    || !/rails\.action_controller\.SessionStore should be rails\.action_controller\.KeyValueStore<Dynamic>/.test(strictOutput)) {
    process.stderr.write(strictOutput);
    fail("-D reflaxe_ruby_strict_session_values should reject String session keys and the KeyValueStore<Dynamic> view.");
  }

  for (const negative of [
    { main: "InvalidSessionValueMain", pattern: /String should be Int/ },
    { main: "InvalidSessionObjectMain", pattern: /\{ path : String \} should be String/ },
    { main: "InvalidSessionNameCaseMain", pattern: /SessionKey name "visitCount" is not a Rails session key name/ },
    { main: "InvalidSessionNameLiteralMain", pattern: /SessionKey needs the Rails name as a string literal/ },
    { main: "InvalidSessionNameOwnedMain", pattern: /Rails writes the session key "_csrf_token" itself/ },
  ]) {
    const result = compileSession(negative.main);
    if (result.status === 0 || !negative.pattern.test(result.stdout + result.stderr)) {
      process.stderr.write(`${result.stdout}\n${result.stderr}`);
      fail(`${negative.main} should fail with ${negative.pattern}.`);
    }
  }
}

function fail(message) {
  console.error(`[action-controller-params] ${message}`);
  process.exit(1);
}

function compileWithFirstAvailableReflaxe(options = {}) {
  // A present vendored compiler is authoritative. Falling through after a local
  // compile failure can produce a false green against a sibling checkout.
  const candidates = existsSync(join(reflaxeCandidates[0], "reflaxe", "ReflectCompiler.hx"))
    ? [reflaxeCandidates[0]]
    : reflaxeCandidates.slice(1);
  for (const reflaxeSrc of candidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    const result = run("haxe", [
      "-D",
      `ruby_output=${options.outputDir ?? outputDir}`,
      "-D",
      "reflaxe_runtime",
      "-D",
      "reflaxe_ruby_rails",
      ...(options.defines ?? []).flatMap((define) => ["-D", define]),
      "-cp",
      join(root, "src"),
      "-cp",
      options.classPath ?? join(root, "examples", "action_controller_params"),
      "-cp",
      join(root, "examples", "action_controller_params"),
      "-cp",
      join(root, "std"),
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      options.main ?? "Main",
    ], { allowFailure: true });
    if (result.status === 0 || options.allowFailure) {
      return result;
    }
    reportHaxeFailure(result);
  }
  return null;
}

// The same compile as the snapshot case of the fixture, whose `Main` would
// clash with the example's `Main` on the class path of the helper above.
function compileFixture(name, fixtureOutputDir) {
  rmSync(fixtureOutputDir, { force: true, recursive: true });
  const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
  const result = run("haxe", [
    "-D", `ruby_output=${fixtureOutputDir}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_strict_examples",
    "-D", "reflaxe_ruby_rails",
    "-cp", join(root, "src"),
    "-cp", join(root, "test", "fixtures", name, "src_haxe"),
    "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", "Main",
  ], { allowFailure: true });
  if (result.status !== 0) {
    reportHaxeFailure(result);
    fail(`The ${name} fixture did not compile.`);
  }
}

function writeInvalidFixtures() {
  mkdirSync(invalidSourceDir, { recursive: true });
  writeFileSync(join(invalidSourceDir, "InvalidRenderMain.hx"), [
    "class InvalidRenderMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.render({plain: \"bad\", status: \"created\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRedirectMain.hx"), [
    "class InvalidRedirectMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.redirectToOptions({action: \"index\", status: \"see_other\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidSendMain.hx"), [
    "class InvalidSendMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.sendData(\"bad\", {filename: \"bad.txt\", status: \"ok\"});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidFreshnessMain.hx"), [
    "class InvalidFreshnessMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.freshWhen({etag: 1});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidResponderMain.hx"), [
    "class InvalidResponderMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.respondTo(function(format) {",
    "\t\t\tformat.json(\"bad\");",
    "\t\t});",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRequestFormatMain.hx"), [
    "class InvalidRequestFormatMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tvar format:String = controller.request.format();",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRequestVariantMain.hx"), [
    "class InvalidRequestVariantMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tvar variant:String = controller.request.variant();",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRequestFormatsMain.hx"), [
    "class InvalidRequestFormatsMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tvar formats:String = controller.request.formats();",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRequestAcceptsMain.hx"), [
    "class InvalidRequestAcceptsMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tvar accepts:String = controller.request.accepts();",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRequestNegotiateMimeMain.hx"), [
    "class InvalidRequestNegotiateMimeMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.request.negotiateMime([\"html\"]);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidRequestSetVariantMain.hx"), [
    "class InvalidRequestSetVariantMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller = new controllers.TodosController();",
    "\t\tcontroller.request.setVariant([\"phone\"]);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidLifecycleMissingMain.hx"), [
    "import invalid_controllers.MissingLifecycleController;",
    "class InvalidLifecycleMissingMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:MissingLifecycleController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidLifecycleHandlerMain.hx"), [
    "import invalid_controllers.BadLifecycleHandlerController;",
    "class InvalidLifecycleHandlerMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:BadLifecycleHandlerController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidLifecycleActionMain.hx"), [
    "import invalid_controllers.BadLifecycleActionController;",
    "class InvalidLifecycleActionMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:BadLifecycleActionController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidLifecyclePrivateActionMain.hx"), [
    "import invalid_controllers.PrivateLifecycleActionController;",
    "class InvalidLifecyclePrivateActionMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:PrivateLifecycleActionController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidSkipLifecycleHandlerMain.hx"), [
    "import invalid_controllers.BadSkipLifecycleHandlerController;",
    "class InvalidSkipLifecycleHandlerMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:BadSkipLifecycleHandlerController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidLifecycleContentsMain.hx"), [
    "import invalid_controllers.BadLifecycleContentsController;",
    "class InvalidLifecycleContentsMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:BadLifecycleContentsController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "InvalidForgeryProtectionMain.hx"), [
    "import invalid_controllers.BadForgeryProtectionController;",
    "class InvalidForgeryProtectionMain {",
    "\tstatic function main():Void {",
    "\t\tvar controller:BadForgeryProtectionController = null;",
    "\t\tSys.println(controller == null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  mkdirSync(join(invalidSourceDir, "invalid_controllers"), { recursive: true });
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "MissingLifecycleController.hx"), [
    "package invalid_controllers;",
    "",
    "@:railsController",
    "class MissingLifecycleController extends rails.action_controller.Base {",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "BadLifecycleHandlerController.hx"), [
    "package invalid_controllers;",
    "",
    "import rails.macros.ControllerDsl.*;",
    "",
    "@:railsController",
    "class BadLifecycleHandlerController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = {",
    "\t\tbeforeAction(missingHandler);",
    "\t}",
    "",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "BadLifecycleActionController.hx"), [
    "package invalid_controllers;",
    "",
    "import rails.macros.ControllerDsl.*;",
    "",
    "@:railsController",
    "class BadLifecycleActionController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = {",
    "\t\tbeforeAction(authenticateUser, {only: [missingAction]});",
    "\t}",
    "",
    "\tfunction authenticateUser() {}",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "PrivateLifecycleActionController.hx"), [
    "package invalid_controllers;",
    "",
    "import rails.macros.ControllerDsl.*;",
    "",
    "@:railsController",
    "class PrivateLifecycleActionController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = {",
    "\t\tbeforeAction(authenticateUser, {only: [index, loadTenant]});",
    "\t}",
    "",
    "\tfunction authenticateUser() {}",
    "\tfunction loadTenant() {}",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "BadSkipLifecycleHandlerController.hx"), [
    "package invalid_controllers;",
    "",
    "import rails.macros.ControllerDsl.*;",
    "",
    "@:railsController",
    "class BadSkipLifecycleHandlerController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = {",
    "\t\tskipBeforeAction(missingHandler);",
    "\t}",
    "",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "BadLifecycleContentsController.hx"), [
    "package invalid_controllers;",
    "",
    "@:railsController",
    "class BadLifecycleContentsController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = {",
    "\t\t\"not a lifecycle declaration\";",
    "\t}",
    "",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "invalid_controllers", "BadForgeryProtectionController.hx"), [
    "package invalid_controllers;",
    "",
    "import rails.action_controller.ForgeryProtectionStrategy;",
    "import rails.macros.ControllerDsl.*;",
    "",
    "@:railsController",
    "class BadForgeryProtectionController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = {",
    "\t\tprotectFromForgery({with: ForgeryProtectionStrategy.exception, mode: \"bad\"});",
    "\t}",
    "",
    "\tpublic function index() {}",
    "}",
    "",
  ].join("\n"));
}

function materializeRuntimeRailsApp() {
  rmSync(runtimeAppDir, { force: true, recursive: true });
  copyTree(join(outputDir, "app"), join(runtimeAppDir, "app"));
  // The Haxe-authored request tests. `rails test` runs every test/**/*_test.rb,
  // and the evidence check below requires a passing line for each of them.
  copyTree(join(outputDir, "test"), join(runtimeAppDir, "test"));
  // The private-actions fixture: its controller joins the app, and the support
  // class, which no autoloader owns here, is loaded by the test that uses it.
  copyFileSync(join(privateActionsOutputDir, "app", "controllers", "reports_controller.rb"), join(runtimeAppDir, "app", "controllers", "reports_controller.rb"));
  mkdirSync(join(runtimeAppDir, "test", "support"), { recursive: true });
  copyFileSync(join(privateActionsOutputDir, "app", "lib", "railshx", "generated", "support", "report_labels.rb"), join(runtimeAppDir, "test", "support", "report_labels.rb"));
  copyPrivateStateArtifacts("controller", privateStateOutputDir, runtimeAppDir);
  copyFileSync(join(lowLevelOutputDir, "app", "controllers", "low_level_controller.rb"), join(runtimeAppDir, "app", "controllers", "low_level_controller.rb"));

  // `bundle exec rails ...` finds the app through bin/rails. Without it the
  // command prints the `rails new` usage text, exits with 0, and does nothing.
  writeRailsCommandFiles(runtimeAppDir);

  writeFile("Gemfile", `source "https://rubygems.org"

gem "rails", ">= 7.0"
`);

  writeFile("config/application.rb", `require "rails"
require "active_record"
require "action_controller/railtie"

module ActionControllerParamsRuntime
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    # The setting of config/environments/test.rb in a generated Rails app.
    config.action_controller.allow_forgery_protection = false
  end
end
`);

  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  writeFile("config/routes.rb", `Rails.application.routes.draw do
  get "/runtime", to: "todos#runtime_ok"
  get "/runtime-named-status", to: "todos#runtime_named_status"
  get "/runtime-redirect-status", to: "todos#runtime_redirect_status"
  get "/runtime-head-status", to: "todos#runtime_head_status"
  get "/runtime-head-named-status", to: "todos#runtime_head_named_status"
  get "/todos", to: "todos#index"
  # test/fixtures/rails_low_level_controller
  get "/low-level", to: "low_level#index"
  post "/dynamic-permit", to: "low_level#dynamic_permit"
  get "/redirect-by-action", to: "low_level#redirect_by_action"
  get "/redirect-by-action-status", to: "low_level#redirect_by_action_status"
  get "/session-visit", to: "todos#session_visit"
  get "/session-forget", to: "todos#session_forget"
  # Routes that name private Haxe methods, as a Rails-owned routes.rb could.
  get "/todos/load-tenant", to: "todos#load_tenant"
  get "/reports", to: "reports#index"
  get "/reports/summary", to: "reports#summary"
  # A route that names the reader of a private Haxe variable (haxe_ruby-fj0j.43).
  get "/tally", to: "tally#index"
  get "/tally/heading", to: "tally#heading"
end
`);

  writeFile("app/controllers/application_controller.rb", `class ApplicationController < ActionController::Base
end
`);

  // The generated controller names ActiveRecord::RecordNotFound, so the app
  // loads ActiveRecord, but it has no database. rails/test_help would set up
  // fixtures and fail with ActiveRecord::ConnectionNotDefined, so the helper
  // loads only the request-test parts.
  writeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "active_support/testing/autorun"
require "active_support/test_case"
require "action_dispatch/testing/integration"
`);

  writeFile("test/controllers/action_controller_params_runtime_test.rb", `require "test_helper"

class ActionControllerParamsRuntimeTest < ActionDispatch::IntegrationTest
  test "generated RailsHx controller handles a Rails request" do
    get "/runtime"

    assert_response :success
    assert_equal "runtime ok", response.body
  end

  test "generated RailsHx controller accepts a runtime typed status" do
    get "/runtime-named-status"

    assert_response :success
    assert_equal "runtime named status", response.body
  end

  # A String status makes Rack answer with the HTTP status 0, so each test
  # below asserts the exact status code, not only a response class.
  test "redirect_to accepts a Status passed through a method parameter" do
    get "/runtime-redirect-status"

    assert_equal 303, response.status
    assert_redirected_to "/runtime"
  end

  test "redirect_to options accept a runtime named Status" do
    get "/redirect-by-action-status"

    assert_equal 301, response.status
    assert_redirected_to "/low-level"

    get "/redirect-by-action"
    assert_equal 302, response.status
    assert_redirected_to "/low-level"
  end

  test "head accepts a Status passed through a method parameter" do
    get "/runtime-head-status"

    assert_equal 204, response.status
    assert_equal "", response.body
  end

  test "head accepts a runtime named Status" do
    get "/runtime-head-named-status"

    assert_equal 202, response.status
    assert_equal "", response.body
  end

  test "dynamic PermitSpec key preserves nested strong-params behavior" do
    post "/dynamic-permit", params: {
      todo: { metadata: { source: "typed", ignored: "drop" }, ignored: "drop" }
    }, as: :json

    assert_response :success
    assert_equal({"metadata" => {"source" => "typed"}}, JSON.parse(response.body))
  end

  # Each response shows the session values that came back from the previous
  # request, so the second request reads what the first one stored through the
  # encrypted JSON session cookie. A value that the typed keys would reject
  # changes on that trip (an object becomes a Hash with String keys).
  test "typed session keys keep their value types across requests" do
    assert_equal ActionDispatch::Session::CookieStore, Rails.application.config.session_store
    assert_equal :json, Rails.application.config.action_dispatch.cookies_serializer

    get "/session-visit"
    assert_response :success
    assert_equal({"visits" => nil, "trail" => nil, "ratio" => nil, "returning" => nil, "path" => nil}, JSON.parse(response.body))

    get "/session-visit"
    assert_response :success
    first = JSON.parse(response.body)
    assert_equal({"visits" => 1, "trail" => [1], "ratio" => 0.25, "returning" => true, "path" => "/session-visit"}, first)
    assert_kind_of Integer, first["visits"]
    assert_kind_of Float, first["ratio"]
    assert(first["trail"].all?(Integer))

    get "/session-visit"
    second = JSON.parse(response.body)
    assert_equal 2, second["visits"]
    assert_equal [1, 2], second["trail"]
    assert_equal 0.5, second["ratio"]

    get "/session-forget"
    assert_equal({"forgotten" => 3}, JSON.parse(response.body))

    get "/session-visit"
    after_forget = JSON.parse(response.body)
    assert_nil after_forget["visits"]
    assert_equal [1, 2, 3], after_forget["trail"]
  end
end
`);

  writeFile("test/controllers/private_actions_runtime_test.rb", `require "test_helper"

# A private Haxe method of a controller is a private Ruby method
# (haxe_ruby-fj0j.41). Rails runs only public instance methods as actions, and
# still calls a private method as a filter or a rescue handler.
class PrivateActionsRuntimeTest < ActionDispatch::IntegrationTest
  test "private filters and rescue handlers of the example are not actions" do
    %w[authenticate_user audit_response load_tenant not_found csrf_failure].each do |name|
      assert_not_includes TodosController.action_methods, name
      assert_includes TodosController.private_instance_methods(false), name.to_sym
    end
    assert_includes TodosController.action_methods, "create"

    get "/todos/load-tenant"
    assert_response :not_found
  end

  test "a route to a private helper finds no action" do
    assert_equal ["index"], ReportsController.action_methods.to_a

    get "/reports/summary"
    assert_response :not_found

    # The action calls the private getter and helper on self.
    get "/reports"
    assert_response :success
    assert_equal "Reports: ok", response.body
  end

  test "other receivers reach the private methods through __send__" do
    load Rails.root.join("test/support/report_labels.rb").to_s
    controller = ReportsController.new

    assert_equal "ok", ReportsController.summary_of(controller)
    assert_equal "Reports / ok", Support::ReportLabels.heading(controller)
    assert_raises(NoMethodError) { controller.summary }
  end
end
`);

  writeFile("test/controllers/private_state_runtime_test.rb", `require "test_helper"

# The accessors of a private Haxe instance variable of a controller are
# private Ruby methods (haxe_ruby-fj0j.43). Earlier releases declared them
# public, so action_methods listed heading and heading= and a route naming the
# reader ran it as an action.
class PrivateStateRuntimeTest < ActionDispatch::IntegrationTest
  test "the accessors of a private variable are not actions" do
    assert_equal ["index"], TallyController.action_methods.to_a
    assert_includes TallyController.private_instance_methods(false), :heading
    assert_includes TallyController.private_instance_methods(false), :heading=

    get "/tally/heading"
    assert_response :not_found

    # The filter sets the variable and the action reads it, both on self.
    get "/tally"
    assert_response :success
    assert_equal "Tally", response.body
  end

  test "Haxe code reaches the variable on another controller object" do
    controller = TallyController.new
    controller.instance_variable_set(:@heading, "Elsewhere")

    assert_equal "Elsewhere", TallyController.heading_of(controller)
    assert_raises(NoMethodError) { controller.heading }
  end
end
`);
}

function syntaxCheckRuntimeRailsApp() {
  for (const file of [
    "app/controllers/application_controller.rb",
    "app/controllers/todos_controller.rb",
    "config/application.rb",
    "config/environment.rb",
    "config/routes.rb",
    "test/controllers/action_controller_params_runtime_test.rb",
    "test/controllers/private_actions_runtime_test.rb",
    "app/controllers/reports_controller.rb",
    "app/controllers/low_level_controller.rb",
    "test/controllers/private_state_runtime_test.rb",
    "app/controllers/tally_controller.rb",
    "test/support/report_labels.rb",
    "test/generated/controllers/status_assertion_haxe_test.rb",
  ]) {
    run("ruby", ["-c", join(runtimeAppDir, file)]);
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
  const path = join(runtimeAppDir, relativePath);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
}

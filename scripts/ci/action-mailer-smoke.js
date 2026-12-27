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
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { requireRailsRanTests, writeRailsCommandFiles } = require("./lib/rails-test-evidence");
const { expectArtifactConstructorRules } = require("./lib/rails-artifact-constructors");
const { compilePrivateStateFixture, copyPrivateStateArtifacts, expectPublicWriterRule } = require("./lib/rails-private-state");
const { expectUserCodeErrors, userCodeModels, wrongColumn } = require("./lib/user-code-errors");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "action_mailer");
const generatedMinitestMailerDir = join(root, "test", ".generated", "action_mailer_generator_minitest");
const generatedMinitestMailerOutputDir = join(root, "test", ".generated", "action_mailer_generator_minitest_out");
const generatedMailerDir = join(root, "test", ".generated", "action_mailer_generator_rspec");
const runtimeAppDir = join(root, "test", ".generated", "action_mailer_runtime");
const invalidSourceDir = join(root, "test", ".generated", "action_mailer_invalid_src");
const invalidOutputDir = join(root, "test", ".generated", "action_mailer_invalid_out");
// test/fixtures/rails_private_state: a mailer whose private Haxe variable has
// private Ruby accessors (haxe_ruby-fj0j.43).
const privateStateOutputDir = join(root, "test", ".generated", "action_mailer_private_state");
// test/fixtures/rails_mailer_lifecycle: the delivery callbacks, `rescueFrom`,
// computed defaults, and `mailViews` (haxe_ruby-5ef1.50).
const deliveryOutputDir = join(root, "test", ".generated", "action_mailer_delivery");
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
let currentStage = "startup";

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stderr.write(`[action-mailer] failed during ${currentStage}: ${command} ${args.join(" ")}\n`);
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

rmSync(outputDir, { force: true, recursive: true });
rmSync(generatedMailerDir, { force: true, recursive: true });
rmSync(generatedMinitestMailerDir, { force: true, recursive: true });
rmSync(generatedMinitestMailerOutputDir, { force: true, recursive: true });
rmSync(runtimeAppDir, { force: true, recursive: true });
rmSync(invalidSourceDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for ActionMailer smoke.");
  process.exit(1);
}

compileActionMailer(outputDir);
run("ruby", [
  "-I",
  join(root, "lib"),
  join(root, "scripts", "rails", "mailer.rb"),
  "UserMailer",
  "welcome",
  "--output",
  generatedMailerDir,
  "--test-adapter",
  "rspec",
]);
assertGeneratedMailerFile("test_haxe/mailers/UserMailerHaxeSpec.hx", [
  "// Demonstrates: a Haxe-authored Rails/RSpec source file for the mailer.",
  '@:railsTestAdapter("rails.rspec")',
  '@:railsTest("mailers/user_mailer_haxe_spec")',
  "class UserMailerHaxeSpec extends ModelTestCase",
  "var mail = UserMailer.withParams({",
  'equal("Welcome from typed RailsHx", mail.subject());',
  'equal(["reader@example.test"], mail.to());',
  "var html = mail.htmlPart().body().decoded();",
  "var text = mail.textPart().body().decoded();",
]);
const generatedMailerTest = readFileSync(join(generatedMailerDir, "test_haxe", "mailers", "UserMailerHaxeSpec.hx"), "utf8");
if (generatedMailerTest.includes("Dynamic")) {
  console.error("Generated mailer test source should not contain Dynamic.");
  process.exit(1);
}

for (const file of [
  "app/mailers/user_mailer.rb",
  "app/views/mailers/user_mailer/welcome.html.erb",
  "app/views/mailers/user_mailer/welcome.text.erb",
  "test/mailers/previews/user_mailer_preview.rb",
  "app/lib/railshx/generated/main.rb",
  "run.rb",
]) {
  const fullPath = join(outputDir, file);
  if (!existsSync(fullPath)) {
    console.error(`Expected ActionMailer output file missing: ${fullPath}`);
    process.exit(1);
  }
}

for (const legacyFile of [
  "app/haxe_gen/mailers/user_mailer.rb",
  "app/haxe_gen/views/welcome_email_html_view.rb",
  "app/haxe_gen/views/welcome_email_text_view.rb",
  "app/haxe_gen/main.rb",
  "config/initializers/hxruby_autoload.rb",
]) {
  const fullPath = join(outputDir, legacyFile);
  if (existsSync(fullPath)) {
    console.error(`ActionMailer smoke should not emit legacy haxe_gen/autoload file: ${fullPath}`);
    process.exit(1);
  }
}

const mailerRuby = readFileSync(join(outputDir, "app", "mailers", "user_mailer.rb"), "utf8");
for (const expected of [
  /require "action_mailer\/railtie"/,
  /class UserMailer < ActionMailer::Base/,
  /def welcome\(email(?:__hx\d+)?, name(?:__hx\d+)?, message(?:__hx\d+)?\)/,
  /self\.attachments\(\)/,
  /self\.attachments\(\)\["welcome\.txt"\] = message(?:__hx\d+)?/,
  /self\.attachments\(\)\.inline\(\)\["welcome\.csv"\] = \{content: .*name,message\\n.*name(?:__hx\d+)?.*message(?:__hx\d+)?.*mime_type: "text\/csv"\}/,
  // `from` and `reply_to` come from the typed `defaults(...)` of the mailer lifecycle.
  /self\.mail\(to: email(?:__hx\d+)?, cc: \["ops@example.test"\], subject: "Welcome to typed RailsHx mail", layout: false\) do \|format(?:__hx\d+)?\|/,
  /format(?:__hx\d+)?\.html \{/,
  /self\.render\(template: "mailers\/user_mailer\/welcome", locals: \{message: locals_message(?:__hx\d+)?, name: locals_name(?:__hx\d+)?, product_name: locals_product_name(?:__hx\d+)?\}\)/,
  /format(?:__hx\d+)?\.text \{/,
  // The text part names the template without the format: inside format.text,
  // Rails adds it. The name "welcome.text" raised ActionView::MissingTemplate.
  /format(?:__hx\d+)?\.text \{ self\.render\(template: "mailers\/user_mailer\/welcome", locals: \{message: locals_message(?:__hx\d+)?, name: locals_name(?:__hx\d+)?, product_name: locals_product_name(?:__hx\d+)?\}\)/,
  /def welcome_from_params\(\)/,
  /email(?:__hx\d+)? = params\[:email\]/,
  /name(?:__hx\d+)? = params\[:name\]/,
  /message(?:__hx\d+)? = params\[:message\]/,
  /subject: "Welcome to typed RailsHx parameterized mail"/,
]) {
  if (!expected.test(mailerRuby)) {
    console.error(`ActionMailer output missing expected line: ${expected}`);
    process.exit(1);
  }
}

if (/gthis(?:__hx\d+)?/.test(mailerRuby)) {
  console.error("ActionMailer output should use Ruby self directly instead of a generated gthis alias");
  process.exit(1);
}

const mainRuby = readFileSync(join(outputDir, "app", "lib", "railshx", "generated", "main.rb"), "utf8");
if (!/UserMailer\.with\(email: "reader@example.test", name: "Ada", message: "Typed parameterized RailsHx mailers are ready\."\)\.welcome_from_params\(\)\.deliver_later\(\)/.test(mainRuby)) {
  console.error("ActionMailer main output missing typed parameterized .with(...).deliver_later call.");
  process.exit(1);
}

const previewRuby = readFileSync(join(outputDir, "test", "mailers", "previews", "user_mailer_preview.rb"), "utf8");
for (const expected of [
  /class UserMailerPreview < ActionMailer::Preview/,
  /def welcome\(\)/,
  /UserMailer\.with\(email: "preview@example.test", name: self\.preview_name\(\), message: "Previewed through typed RailsHx params\."\)\.welcome_from_params\(\)/,
]) {
  if (!expected.test(previewRuby)) {
    console.error(`ActionMailer preview output missing expected line: ${expected}`);
    process.exit(1);
  }
}

const htmlErb = readFileSync(join(outputDir, "app", "views", "mailers", "user_mailer", "welcome.html.erb"), "utf8");
for (const expected of [
  '<section class="email-shell">',
  "<%= name %>",
  "<%= product_name %>",
  "<%= message %>",
]) {
  if (!htmlErb.includes(expected)) {
    console.error(`ActionMailer HTML template missing expected output: ${expected}`);
    process.exit(1);
  }
}

const textErb = readFileSync(join(outputDir, "app", "views", "mailers", "user_mailer", "welcome.text.erb"), "utf8");
for (const expected of ["Hello <%= name %>", "<%= product_name %> mailers are typed.", "<%= message %>"]) {
  if (!textErb.includes(expected)) {
    console.error(`ActionMailer text template missing expected output: ${expected}`);
    process.exit(1);
  }
}

for (const file of [
  "app/mailers/user_mailer.rb",
  "test/mailers/previews/user_mailer_preview.rb",
  "app/lib/railshx/generated/main.rb",
  "run.rb",
]) {
  const result = run("ruby", ["-c", join(outputDir, file)], { allowFailure: true });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
}

writeInvalidFixture();
const invalid = compileActionMailer(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidMain",
  allowFailure: true,
});
if (invalid.status === 0) {
  console.error("Expected invalid ActionMailer locals compile to fail.");
  process.exit(1);
}
if (!/locals do not match the Template<TLocals> contract|has no field message|has no field productName/.test(invalid.stderr + invalid.stdout)) {
  process.stdout.write(invalid.stdout);
  process.stderr.write(invalid.stderr);
  console.error("Invalid ActionMailer locals compile failed for an unexpected reason.");
  process.exit(1);
}

const invalidOptions = compileActionMailer(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidMailOptionsMain",
  allowFailure: true,
});
if (invalidOptions.status === 0) {
  console.error("Expected invalid ActionMailer mail options compile to fail.");
  process.exit(1);
}
if (!/MailAddress|Cannot unify|should be rails\.action_mailer\.MailAddress/.test(invalidOptions.stderr + invalidOptions.stdout)) {
  process.stdout.write(invalidOptions.stdout);
  process.stderr.write(invalidOptions.stderr);
  console.error("Invalid ActionMailer mail options compile failed for an unexpected reason.");
  process.exit(1);
}

const invalidAttachment = compileActionMailer(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidAttachmentMain",
  allowFailure: true,
});
if (invalidAttachment.status === 0) {
  console.error("Expected invalid ActionMailer attachment compile to fail.");
  process.exit(1);
}
if (!/String|Cannot unify/.test(invalidAttachment.stderr + invalidAttachment.stdout)) {
  process.stdout.write(invalidAttachment.stdout);
  process.stderr.write(invalidAttachment.stderr);
  console.error("Invalid ActionMailer attachment compile failed for an unexpected reason.");
  process.exit(1);
}

const invalidParams = compileActionMailer(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidMailerParamsMain",
  allowFailure: true,
});
if (invalidParams.status === 0) {
  console.error("Expected invalid ActionMailer parameterized params compile to fail.");
  process.exit(1);
}
if (!/WelcomeMailerParams|has no field message|requires field message|String|Cannot unify/.test(invalidParams.stderr + invalidParams.stdout)) {
  process.stdout.write(invalidParams.stdout);
  process.stderr.write(invalidParams.stderr);
  console.error("Invalid ActionMailer parameterized params compile failed for an unexpected reason.");
  process.exit(1);
}

// A mail action named `new` (haxe_ruby-jlqg.83). Rails sends mail through a
// call on the mailer class, and `NoticeMailer.new(...)` creates a mailer
// instead of reaching the action: it raised ArgumentError, or returned a
// mailer whose `deliver_now` raised NoMethodError. A snapshot cannot show a
// compile that must fail.
const invalidNewAction = compileActionMailer(invalidOutputDir, {
  classPath: invalidSourceDir,
  main: "InvalidMailerNewActionMain",
  allowFailure: true,
});
const invalidNewActionOutput = invalidNewAction.stderr + invalidNewAction.stdout;
if (invalidNewAction.status === 0
  || !/InvalidMailerNewActionMain\.hx:6: [^\n]*\[RHX2022\] Mailer action NoticeMailer\.newNotice cannot have the Ruby name `new`\./.test(invalidNewActionOutput)
  || !invalidNewActionOutput.includes('Rename the method and remove @:native("new").')) {
  process.stdout.write(invalidNewAction.stdout);
  process.stderr.write(invalidNewAction.stderr);
  console.error("A mailer action with the Ruby name `new` should fail with RHX2022 at the method.");
  process.exit(1);
}

for (const [main, expectedError] of [
  ["InvalidPreviewStaticMain", "@:railsMailerPreview methods must be instance methods so Rails can expose them as previews."],
  ["InvalidPreviewArgsMain", "@:railsMailerPreview methods must not declare parameters; build preview inputs inside the method body."],
  ["InvalidPreviewPathMain", "@:railsMailerPreview path must be a safe Rails preview path relative to test/mailers/previews."],
  ["EmptyPreviewMain", "@:railsMailerPreview classes must define at least one public instance preview method."],
  ["DuplicatePreviewMain", "@:railsMailerPreview emits duplicate preview file test/mailers/previews/duplicate_preview.rb"],
]) {
  const invalidPreview = compileActionMailer(invalidOutputDir, {
    classPath: invalidSourceDir,
    main,
    allowFailure: true,
  });
  const output = invalidPreview.stderr + invalidPreview.stdout;
  if (invalidPreview.status === 0 || !output.includes(expectedError)) {
    process.stdout.write(invalidPreview.stdout);
    process.stderr.write(invalidPreview.stderr);
    console.error(`Invalid ActionMailer preview ${main} did not report: ${expectedError}`);
    process.exit(1);
  }
}

stage("mail render locals", checkMailRenderLocals);
stage("mailer lifecycle declarations", checkMailerLifecycle);
stage("errors of user code in mailer macros", checkUserCodeErrors);
// A constructor of a mailer that Rails creates itself never ran, so its code
// and an instance variable's initial value are refused (RHX2029,
// haxe_ruby-5ef1.48); a constructor that only calls super keeps its output.
stage("mailer constructor rules", () => expectArtifactConstructorRules("mailer", { workRoot: invalidOutputDir, label: "action-mailer" }));

stage("delivery fixture", compileDeliveryFixture);
stage("private state fixture", () => compilePrivateStateFixture(privateStateOutputDir, "action-mailer"));
// A public mailer variable keeps its public accessor and warns (RHX2033).
stage("public mailer variable rule", () => expectPublicWriterRule("mailer", { workRoot: invalidOutputDir, label: "action-mailer" }));
stage("generated mailer compile", compileGeneratedMailer);
stage("runtime materialization", materializeRuntimeRailsApp);
stage("runtime ruby syntax", () => syntaxCheck([
  "app/mailers/user_mailer.rb",
  "app/mailers/tally_mailer.rb",
  "test/mailers/tally_mailer_test.rb",
  "config/application.rb",
  "config/environment.rb",
  "test/mailers/user_mailer_test.rb",
  "test/mailers/previews/user_mailer_preview.rb",
]));

const bundleProbe = stage("runtime bundle probe", () => run("bundle", ["check"], {
  cwd: runtimeAppDir,
  allowFailure: true,
}));
if (bundleProbe.status !== 0) {
  if (requireRails) {
    assertRuntimeRubySupportsRails();
    process.stdout.write("[action-mailer] Rails bundle missing; running bundle install because REQUIRE_RAILS=1.\n");
    stage("runtime bundle install", () => run("bundle", ["install"], { cwd: runtimeAppDir }));
  } else {
    process.stdout.write("[action-mailer] Rails bundle is not available for the generated ActionMailer app; skipped runtime Rails test pass.\n");
    process.stdout.write("[action-mailer] Set REQUIRE_RAILS=1 to install app gems and make this lane mandatory.\n");
    process.exit(0);
  }
}

// `-v` prints one line for each test. The lane requires a passing line for
// every test of the app, because an exit status of 0 does not prove that
// Rails ran them (see lib/rails-test-evidence.js).
const railsTests = stage("runtime mailer tests", () => run("bundle", ["exec", "rails", "test", "-v"], {
  cwd: runtimeAppDir,
  allowFailure: true,
  env: { ...process.env, RAILS_ENV: "test" },
}));
requireRailsRanTests({
  label: "action-mailer",
  appDir: runtimeAppDir,
  requiredFiles: ["account_mailer", "admin/notice_mailer", "news_mailer"].map((name) => `test/generated/mailers/${name}_haxe_test.rb`).concat("test/generated/mailers/alert_mailer_haxe_test.rb"),
  output: `${railsTests.stdout}${railsTests.stderr}`,
});
stage("generated mailer test needs its templates", checkGeneratedMailerTestNeedsTemplates);

// Compiles the mailer, the views and the test that `hxruby:mailer` writes. The
// runtime app then runs that test as the user of the generator would.
function compileGeneratedMailer() {
  for (const args of [["AccountMailer"], ["Admin::Notice"], ["News", "--rails-views"]]) {
    run("ruby", ["-I", join(root, "lib"), join(root, "scripts", "rails", "mailer.rb"), ...args, "--output", generatedMinitestMailerDir]);
  }
  const main = "GeneratedMailerMain";
  writeFileSync(join(generatedMinitestMailerDir, `${main}.hx`), [
    "@:rubyNoEmit",
    `class ${main} {`,
    "\tstatic function main():Void {",
    "\t\tvar test:Class<test_haxe.mailers.AccountMailerHaxeTest> = null;",
    "\t\tvar namespaced:Class<test_haxe.mailers.admin.NoticeMailerHaxeTest> = null;",
    "\t\tvar railsViews:Class<test_haxe.mailers.NewsMailerHaxeTest> = null;",
    "\t}",
    "}",
    "",
  ].join("\n"));
  run("haxe", [
    "-D", `ruby_output=${generatedMinitestMailerOutputDir}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_rails",
    "-cp", join(root, "src"),
    "-cp", generatedMinitestMailerDir,
    "-cp", join(generatedMinitestMailerDir, "src_haxe"),
    "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "--macro", 'include("previews")',
    "-main", main,
  ]);
  for (const file of [
    // The location that Rails looks up, and the one of earlier releases.
    "app/views/admin/notice_mailer/welcome.html.erb",
    "app/views/news_mailer/welcome.text.erb",
    "app/views/mailers/account_mailer/welcome.html.erb",
    "test/mailers/previews/admin/notice_mailer_preview.rb",
  ]) {
    if (!existsSync(join(generatedMinitestMailerOutputDir, file))) {
      console.error(`The compile of the generated mailers did not write ${file}.`);
      process.exit(1);
    }
  }
}

// Rails builds a mail lazily. The generated test once checked only that the
// lazy object exists, so it passed with no template at all. Each missing
// template must now fail it.
function checkGeneratedMailerTestNeedsTemplates() {
  for (const format of ["html", "text"]) {
    const template = join(runtimeAppDir, "app", "views", "mailers", "account_mailer", `welcome.${format}.erb`);
    const source = readFileSync(template, "utf8");
    rmSync(template);
    const result = run("bundle", ["exec", "rails", "test", "test/generated/mailers/account_mailer_haxe_test.rb"], {
      cwd: runtimeAppDir,
      allowFailure: true,
      env: { ...process.env, RAILS_ENV: "test" },
    });
    writeFileSync(template, source);
    const output = result.stdout + result.stderr;
    if (result.status === 0 || !output.includes("Missing template mailers/account_mailer/welcome")) {
      process.stderr.write(output);
      console.error(`The generated mailer test should fail when its ${format} template is missing.`);
      process.exit(1);
    }
  }
}

function compileActionMailer(targetDir, options = {}) {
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
    options.classPath ?? join(root, "examples", "action_mailer"),
    "-cp",
    join(root, "examples", "action_mailer"),
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "--macro",
    'include("previews")',
    "-main",
    options.main ?? "Main",
  ];
  return run("haxe", args, { allowFailure: options.allowFailure });
}

// `MailRenderOptions.locals` was `Dynamic` (haxe_ruby-fj0j.39). A snapshot
// cannot show what these cases prove: the typed MailerMacro path emits no
// warning (the example compile above); a hand-written mailer render still
// compiles, with a deprecation warning and the Ruby it always produced; the
// strict define rejects it; `MailRenderLocals.unchecked` keeps it explicitly;
// and a scalar, which Rails rejects at render time, is a compile error.
function checkMailRenderLocals() {
  const sourceDir = join(root, "test", ".generated", "action_mailer_render_locals_src");
  const targetDir = join(root, "test", ".generated", "action_mailer_render_locals_out");
  rmSync(sourceDir, { force: true, recursive: true });
  mkdirSync(sourceDir, { recursive: true });
  const mailerMain = (name, imports, localsExpr) => {
    writeFileSync(join(sourceDir, `${name}.hx`), [
      ...imports.map((path) => `import ${path};`),
      "",
      "@:railsMailer",
      `class ${name}Mailer extends rails.action_mailer.Base {`,
      "\tpublic function notice(name:String):Void {",
      '\t\tmail({to: "reader@example.test", subject: "Notice"}, function(format) {',
      "\t\t\tformat.html(function() {",
      `\t\t\t\trender({template: "mailers/notice", locals: ${localsExpr}});`,
      "\t\t\t});",
      "\t\t});",
      "\t}",
      "}",
      "",
      `class ${name} {`,
      "\tstatic function main():Void {",
      `\t\tvar mailer:${name}Mailer = null;`,
      "\t\tSys.println(mailer == null);",
      "\t}",
      "}",
      "",
    ].join("\n"));
  };
  mailerMain("MailRenderLegacyMain", [], "{name: name}");
  mailerMain("MailRenderUncheckedMain", ["rails.action_mailer.MailRenderLocals"], "MailRenderLocals.unchecked({name: name})");
  mailerMain("InvalidMailRenderLocalsMain", [], "3");
  const compile = (main, defines = []) => compileActionMailer(targetDir, { classPath: sourceDir, main, defines, allowFailure: true });
  const expectedRuby = 'self.render(template: "mailers/notice", locals: {name: name})';
  const mailerRuby = (main) => {
    const path = join(targetDir, "app", "mailers", `${main.replace(/([a-z])([A-Z])/g, "$1_$2").toLowerCase()}_mailer.rb`);
    return existsSync(path) ? readFileSync(path, "utf8") : "";
  };

  const legacy = compile("MailRenderLegacyMain");
  const legacyOutput = legacy.stdout + legacy.stderr;
  if (legacy.status !== 0
    || !/MailRenderLegacyMain\.hx:\d+: [^\n]*Warning : \(WDeprecated\) A mailer render\(\{locals: \.\.\.\}\) does not check the locals against a template/.test(legacyOutput)
    || !mailerRuby("MailRenderLegacyMain").includes(expectedRuby)) {
    process.stderr.write(`${legacyOutput}\n${mailerRuby("MailRenderLegacyMain")}`);
    console.error("A hand-written mailer render should still compile, with a deprecation warning and unchanged Ruby.");
    process.exit(1);
  }
  const strict = compile("MailRenderLegacyMain", ["reflaxe_ruby_strict_mail_render_locals"]);
  if (strict.status === 0 || !/\{ name : String \} should be Null<rails\.action_mailer\.MailRenderLocals>/.test(strict.stdout + strict.stderr)) {
    process.stderr.write(strict.stdout + strict.stderr);
    console.error("-D reflaxe_ruby_strict_mail_render_locals should reject hand-written mailer render locals.");
    process.exit(1);
  }
  for (const defines of [[], ["reflaxe_ruby_strict_mail_render_locals"]]) {
    const unchecked = compile("MailRenderUncheckedMain", defines);
    if (unchecked.status !== 0 || /Warning/.test(unchecked.stdout + unchecked.stderr) || !mailerRuby("MailRenderUncheckedMain").includes(expectedRuby)) {
      process.stderr.write(`${unchecked.stdout}${unchecked.stderr}\n${mailerRuby("MailRenderUncheckedMain")}`);
      console.error("MailRenderLocals.unchecked should compile without a warning and emit the same Ruby.");
      process.exit(1);
    }
  }
  const scalar = compile("InvalidMailRenderLocalsMain");
  if (scalar.status === 0 || !/Int should be Null<rails\.action_mailer\.MailRenderLocals>/.test(scalar.stdout + scalar.stderr)) {
    process.stderr.write(scalar.stdout + scalar.stderr);
    console.error("A scalar mailer render locals value should be a compile error.");
    process.exit(1);
  }
}

// The typed mailer lifecycle (haxe_ruby-5ef1.49): `MailerDsl` checks each
// callback reference and each `defaults` header against the mailer. A
// snapshot cannot show a compile that must fail, so each fixture below must
// stop with its code at the line of the bad declaration. `npm run
// test:snapshots` owns the accepted output (`action_mailer`,
// `rails_mailer_lifecycle`), and the Rails runtime test below proves that
// Rails runs the callbacks and applies the defaults.
function checkMailerLifecycle() {
  const sourceDir = join(root, "test", ".generated", "action_mailer_lifecycle_src");
  const targetDir = join(root, "test", ".generated", "action_mailer_lifecycle_out");
  rmSync(sourceDir, { force: true, recursive: true });
  mkdirSync(sourceDir, { recursive: true });
  const cases = [
    {
      name: "MissingCallback",
      lifecycle: ["beforeAction(setLocale);"],
      at: "beforeAction(setLocale)",
      expected: ['[RHX2031] beforeAction names no method "setLocale" of mailer MissingCallbackMailer.'],
    },
    {
      // A method of another class is not a mailer method: Rails calls the callback by name on the mailer.
      name: "OtherClassCallback",
      preamble: ["class MailerHelpers {", "\tpublic static function setLocale():Void {}", "}", ""],
      lifecycle: ["beforeAction(MailerHelpers.setLocale);"],
      at: "beforeAction(MailerHelpers.setLocale)",
      expected: ["[RHX2031] beforeAction expects a method of this mailer"],
    },
    {
      name: "PublicCallback",
      lifecycle: ["afterAction(trackDelivery);"],
      members: ["public function trackDelivery():Void {}"],
      at: "afterAction(trackDelivery)",
      expected: ["[RHX2031] afterAction names the public method PublicCallbackMailer.trackDelivery.", "declare it without `public`"],
    },
    {
      name: "StaticCallback",
      lifecycle: ["beforeAction(prepare);"],
      members: ["static function prepare():Void {}"],
      at: "beforeAction(prepare)",
      expected: ["[RHX2031] beforeAction names the static method StaticCallbackMailer.prepare."],
    },
    {
      name: "ArgumentCallback",
      lifecycle: ["beforeAction(prepare);"],
      members: ["function prepare(locale:String):Void {}"],
      at: "beforeAction(prepare)",
      expected: ["[RHX2031] beforeAction method ArgumentCallbackMailer.prepare must take no arguments"],
    },
    {
      // Without @:rubyBlockArg the Ruby method takes a positional argument, and Rails' block call would raise.
      name: "AroundWithoutBlock",
      lifecycle: ["aroundAction(wrap);"],
      members: ["function wrap(action:Void->Void):Void {", "\taction();", "}"],
      at: "aroundAction(wrap)",
      expected: ["[RHX2031] aroundAction method AroundWithoutBlockMailer.wrap must take the mail action as its block"],
    },
    {
      name: "PrivateOnlyAction",
      lifecycle: ["beforeAction(prepare, {only: [prepare]});"],
      members: ["function prepare():Void {}"],
      at: "beforeAction(prepare",
      expected: ["[RHX2031] beforeAction only names the private method PrivateOnlyActionMailer.prepare, which is not a mail action."],
    },
    {
      name: "MissingExceptAction",
      lifecycle: ["beforeAction(prepare, {except: [welcom]});"],
      members: ["function prepare():Void {}"],
      at: "beforeAction(prepare",
      expected: ['[RHX2031] beforeAction except names no mail action "welcom" of mailer MissingExceptActionMailer.'],
    },
    {
      name: "UnknownDefault",
      lifecycle: ['defaults({fromAddress: "team@example.test"});'],
      at: "defaults(",
      expected: ['[RHX2032] defaults has no header option "fromAddress".', "from, replyTo, to, cc, bcc, subject, returnPath"],
    },
    {
      // The value is typed against MailDefaults, so Haxe reports the wrong type itself.
      name: "WrongDefaultType",
      lifecycle: ["defaults({from: 42});"],
      at: "defaults(",
      expected: ["Int should be Null<rails.action_mailer.MailAddress>"],
    },
    {
      name: "RuntimeDefault",
      lifecycle: ["defaults({subject: Std.string(Date.now().getFullYear())});"],
      at: "defaults(",
      expected: ['[RHX2032] defaults header "subject" must be a String or Array<String> literal, or a static inline final constant.'],
    },
    {
      name: "DuplicateDefault",
      lifecycle: ['defaults({from: "team@example.test"});', 'defaults({from: "other@example.test"});'],
      at: 'defaults({from: "other@example.test"})',
      expected: ['[RHX2032] defaults sets the header "from" a second time.'],
    },
    {
      name: "OutsideMailer",
      source: (name) => [
        "import rails.macros.MailerDsl.*;",
        "",
        `class ${name} {`,
        "\tstatic final lifecycle = {",
        "\t\tbeforeAction(prepare);",
        "\t};",
        "",
        "\tfunction prepare():Void {}",
        "",
        "\tstatic function main():Void {",
        "\t\tSys.println(lifecycle != null);",
        "\t}",
        "}",
        "",
      ],
      at: "beforeAction(prepare)",
      expected: ["MailerDsl.beforeAction belongs in `static final lifecycle = { ... }` of a @:railsMailer class"],
    },
  ];
  for (const fixture of cases) {
    const mailer = `${fixture.name}Mailer`;
    const lines = fixture.source ? fixture.source(fixture.name) : [
      "import rails.macros.MailerDsl.*;",
      "",
      ...(fixture.preamble ?? []),
      "@:railsMailer",
      `class ${mailer} extends rails.action_mailer.Base {`,
      "\tstatic final lifecycle = {",
      ...fixture.lifecycle.map((line) => `\t\t${line}`),
      "\t};",
      "",
      "\tpublic function welcome(email:String):rails.action_mailer.MessageDelivery {",
      '\t\treturn mail({to: email, subject: "Welcome"});',
      "\t}",
      ...(fixture.members ?? []).map((line) => `\t${line}`),
      "}",
      "",
      `class ${fixture.name} {`,
      "\tstatic function main():Void {",
      `\t\tvar mailer:Class<${mailer}> = ${mailer};`,
      "\t\tSys.println(mailer != null);",
      "\t}",
      "}",
      "",
    ];
    writeFileSync(join(sourceDir, `${fixture.name}.hx`), lines.join("\n"));
    const result = compileActionMailer(targetDir, { classPath: sourceDir, main: fixture.name, allowFailure: true });
    const output = result.stdout + result.stderr;
    const location = `${fixture.name}.hx:${lines.findIndex((line) => line.includes(fixture.at)) + 1}:`;
    const reported = output.split("\n").some((line) => line.includes(location) && fixture.expected.every((text) => line.includes(text)));
    if (result.status === 0 || !reported) {
      process.stdout.write(output);
      console.error(`Mailer lifecycle fixture ${fixture.name} did not fail with ${fixture.expected.join(" / ")} at ${location}`);
      process.exit(1);
    }
  }
}

/** Code of the user that the mailer macros type: a callback body, a default header, and the locals of a mail. */
function checkUserCodeErrors() {
  const file = "mailers/EntryMailer.hx";
  expectUserCodeErrors({
    label: "action-mailer",
    dir: join(root, "test", ".generated", "action_mailer_user_code"),
    sources: {
      ...userCodeModels,
      "UserCodeMain.hx": ["class UserCodeMain {", "\tstatic function main():Void { var used:Class<mailers.EntryMailer> = null; }", "}"],
      [file]: [
        "package mailers;",
        "import models.Entry;",
        "import rails.action_mailer.MessageDelivery;",
        "import rails.action_view.Template;",
        "import rails.macros.MailerDsl.*;",
        "import rails.macros.MailerMacro;",
        "import views.EntryView;",
        "@:railsMailer",
        "class EntryMailer extends rails.action_mailer.Base {",
        "\tstatic final lifecycle = {",
        "\t\tdefaults({from: sender()});",
        "\t\tbeforeAction(prepare);",
        "\t};",
        '\tstatic function sender():String { return Entry.where({inDefault: "x"}).first().title; }',
        '\tfunction prepare():Void { Entry.where({inFilter: "x"}); }',
        "\tpublic function show():MessageDelivery {",
        '\t\treturn MailerMacro.mailHtml(this, {to: "a@example.test"}, Template.of(EntryView), {name: Entry.where({inLocals: "x"}).first().title});',
        "\t}",
        "}",
      ],
    },
    expected: [wrongColumn(file, "inDefault"), wrongColumn(file, "inFilter"), wrongColumn(file, "inLocals")],
    compile: (classPath) => compileActionMailer(invalidOutputDir, { classPath, main: "UserCodeMain", allowFailure: true }),
  });
}

function assertGeneratedMailerFile(relativePath, snippets) {
  const path = join(generatedMailerDir, relativePath);
  if (!existsSync(path)) {
    console.error(`Expected generated mailer file missing: ${path}`);
    process.exit(1);
  }
  const content = readFileSync(path, "utf8");
  for (const snippet of snippets) {
    if (!content.includes(snippet)) {
      console.error(`${relativePath} missing expected output: ${snippet}`);
      process.exit(1);
    }
  }
}

function writeInvalidFixture() {
  mkdirSync(invalidSourceDir, { recursive: true });
  writeFileSync(
    join(invalidSourceDir, "InvalidMain.hx"),
    [
      "import mailers.UserMailer;",
      "import rails.action_view.Template;",
      "import rails.macros.MailerMacro;",
      "import views.WelcomeEmailHtmlView;",
      "",
      "class InvalidMain {",
      "\tstatic function main():Void {",
      "\t\tMailerMacro.mailHtml(new UserMailer(), {to: \"reader@example.test\", subject: \"Broken\"},",
      "\t\t\tTemplate.of(WelcomeEmailHtmlView), {name: \"Ada\"});",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidMailOptionsMain.hx"),
    [
      "import mailers.UserMailer;",
      "import rails.action_view.Template;",
      "import rails.macros.MailerMacro;",
      "import views.WelcomeEmailHtmlView;",
      "import views.WelcomeEmailView.WelcomeEmailLocals;",
      "",
      "class InvalidMailOptionsMain {",
      "\tstatic function main():Void {",
      "\t\tvar locals:WelcomeEmailLocals = {name: \"Ada\", message: \"Hi\", productName: \"RailsHx\"};",
      "\t\tMailerMacro.mailHtml(new UserMailer(), {to: {address: \"reader@example.test\"}, subject: \"Broken\"},",
      "\t\t\tTemplate.of(WelcomeEmailHtmlView), locals);",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidAttachmentMain.hx"),
    [
      "import mailers.UserMailer;",
      "",
      "class InvalidAttachmentMain {",
      "\tstatic function main():Void {",
      "\t\tvar mailer = new UserMailer();",
      "\t\tmailer.attachments().add(\"bad.txt\", {raw: \"bad\"});",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidMailerParamsMain.hx"),
    [
      "import mailers.UserMailer;",
      "",
      "class InvalidMailerParamsMain {",
      "\tstatic function main():Void {",
      "\t\tUserMailer.withParams({email: \"reader@example.test\", name: \"Ada\"}).welcomeFromParams();",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidMailerNewActionMain.hx"),
    [
      "@:railsMailer",
      "class NoticeMailer extends rails.action_mailer.Base {",
      "\t// Haxe reserves `new` for the constructor, so the Ruby name comes from",
      "\t// @:native, as for the controller action `new`.",
      "\t@:native(\"new\")",
      "\tpublic function newNotice(email:String):rails.action_mailer.MessageDelivery {",
      "\t\treturn mail({to: email, subject: \"New notice\"});",
      "\t}",
      "}",
      "",
      "class InvalidMailerNewActionMain {",
      "\tstatic function main():Void {",
      "\t\tvar mailer:Class<NoticeMailer> = NoticeMailer;",
      "\t\tSys.println(mailer != null);",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidPreviewStaticMain.hx"),
    [
      '@:railsMailerPreview("invalid_static_preview")',
      "class InvalidStaticPreview {",
      "\tpublic static function welcome():Void {}",
      "}",
      "",
      "class InvalidPreviewStaticMain {",
      "\tstatic function main():Void {",
      "\t\tvar preview:Class<InvalidStaticPreview> = null;",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidPreviewArgsMain.hx"),
    [
      '@:railsMailerPreview("invalid_args_preview")',
      "class InvalidArgsPreview {",
      "\tpublic function welcome(id:Int):Void {}",
      "}",
      "",
      "class InvalidPreviewArgsMain {",
      "\tstatic function main():Void {",
      "\t\tvar preview:Class<InvalidArgsPreview> = null;",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "InvalidPreviewPathMain.hx"),
    [
      '@:railsMailerPreview("../invalid_preview")',
      "class InvalidPathPreview {",
      "\tpublic function welcome():Void {}",
      "}",
      "",
      "class InvalidPreviewPathMain {",
      "\tstatic function main():Void {",
      "\t\tvar preview:Class<InvalidPathPreview> = null;",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "EmptyPreviewMain.hx"),
    [
      '@:railsMailerPreview("empty_preview")',
      "class EmptyPreview {}",
      "",
      "class EmptyPreviewMain {",
      "\tstatic function main():Void {",
      "\t\tvar preview:Class<EmptyPreview> = null;",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(invalidSourceDir, "DuplicatePreviewMain.hx"),
    [
      '@:railsMailerPreview("duplicate_preview")',
      "class FirstDuplicatePreview {",
      "\tpublic function welcome():Void {}",
      "}",
      "",
      '@:railsMailerPreview("duplicate_preview")',
      "class SecondDuplicatePreview {",
      "\tpublic function welcome():Void {}",
      "}",
      "",
      "class DuplicatePreviewMain {",
      "\tstatic function main():Void {",
      "\t\tvar first:Class<FirstDuplicatePreview> = null;",
      "\t\tvar second:Class<SecondDuplicatePreview> = null;",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );
}

function compileDeliveryFixture() {
  rmSync(deliveryOutputDir, { force: true, recursive: true });
  // The fixture has a `Main` of its own, so it compiles without the class path of the example.
  run("haxe", [
    "-D", `ruby_output=${deliveryOutputDir}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_rails",
    "-cp", join(root, "src"),
    "-cp", join(root, "test", "fixtures", "rails_mailer_lifecycle", "src_haxe"),
    "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", "Main",
  ]);
}

function materializeRuntimeRailsApp() {
  mkdirSync(runtimeAppDir, { recursive: true });
  copyTree(join(outputDir, "app"), join(runtimeAppDir, "app"));
  copyTree(join(outputDir, "test", "mailers", "previews"), join(runtimeAppDir, "test", "mailers", "previews"));
  copyPrivateStateArtifacts("mailer", privateStateOutputDir, runtimeAppDir);
  for (const directory of ["app", "config", "test"]) {
    copyTree(join(deliveryOutputDir, directory), join(runtimeAppDir, directory));
  }
  copyTree(join(generatedMinitestMailerOutputDir, "app"), join(runtimeAppDir, "app"));
  copyTree(join(generatedMinitestMailerOutputDir, "test", "generated"), join(runtimeAppDir, "test", "generated"));

  // `bundle exec rails ...` finds the app through bin/rails. Without it the
  // command prints the `rails new` usage text, exits with 0, and does nothing.
  writeRailsCommandFiles(runtimeAppDir);

  writeFile("Gemfile", `source "https://rubygems.org"

gem "rails", "8.1.4.1"
gem "sqlite3", "~> 2.10", ">= 2.10.2"
`);

  // AlertMailer names ActiveRecord::RecordNotFound, and Rails tests need a
  // database when Active Record is loaded.
  writeFile("config/database.yml", `test:
  adapter: sqlite3
  database: ":memory:"
`);
  writeFile("config/application.rb", `require "rails"
require "active_record/railtie"
require "action_mailer/railtie"

module HXRubyActionMailer
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.action_mailer.delivery_method = :test
    config.action_mailer.perform_deliveries = true
    # The exception class of AlertMailer is in the generated directory.
    config.autoload_paths << config.root.join("app/lib/railshx/generated").to_s
  end
end
`);

  writeFile("config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  writeFile("test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
`);

  writeFile("test/mailers/user_mailer_test.rb", `require "test_helper"
require Rails.root.join("app/mailers/user_mailer")
require Rails.root.join("test/mailers/previews/user_mailer_preview")

class UserMailerTest < ActiveSupport::TestCase
  setup do
    ActionMailer::Base.deliveries.clear
  end

  # \`from\` and \`reply_to\` come from the typed \`defaults(...)\` of the
  # mailer lifecycle.
  test "builds typed multipart mail with headers and attachment" do
    mail = UserMailer.welcome("reader@example.test", "Ada", "Typed RailsHx mailers are ready.")

    assert_equal "Welcome to typed RailsHx mail", mail.subject
    assert_equal ["reader@example.test"], mail.to
    assert_equal ["team@example.test"], mail.from
    assert_equal ["ops@example.test"], mail.cc
    assert_equal ["reply@example.test"], mail.reply_to
    assert mail.multipart?
    assert_includes mail.html_part.body.decoded, "Hello Ada"
    assert_includes mail.html_part.body.decoded, "RailsHx mailers are typed."
    assert_includes mail.html_part.body.decoded, "Typed RailsHx mailers are ready."
    assert_includes mail.text_part.body.decoded, "Hello Ada"
    assert_includes mail.text_part.body.decoded, "RailsHx mailers are typed."
    assert_includes mail.text_part.body.decoded, "Typed RailsHx mailers are ready."

    attachment = mail.attachments["welcome.txt"]
    assert attachment
    assert_equal "Typed RailsHx mailers are ready.", attachment.body.decoded

    inline_attachment = mail.attachments["welcome.csv"]
    assert inline_attachment
    # Mail writes the file name after the disposition type.
    assert_equal "inline; filename=welcome.csv", inline_attachment.content_disposition
    assert_equal "text/csv", inline_attachment.mime_type
    assert_includes inline_attachment.body.decoded, "Ada,Typed RailsHx mailers are ready."
  end

  test "deliver_now uses the Rails test delivery collection" do
    assert_difference -> { ActionMailer::Base.deliveries.size }, 1 do
      UserMailer.welcome("reader@example.test", "Ada", "Typed RailsHx mailers are ready.").deliver_now
    end

    delivered = ActionMailer::Base.deliveries.last
    assert_equal "Welcome to typed RailsHx mail", delivered.subject
    assert_equal ["reader@example.test"], delivered.to
  end

  test "builds typed parameterized mail through ActionMailer with params" do
    mail = UserMailer.with(
      email: "reader@example.test",
      name: "Ada",
      message: "Typed RailsHx parameterized mailers are ready."
    ).welcome_from_params

    assert_equal "Welcome to typed RailsHx parameterized mail", mail.subject
    assert_equal ["reader@example.test"], mail.to
    assert_includes mail.html_part.body.decoded, "Hello Ada"
    assert_includes mail.html_part.body.decoded, "Typed RailsHx parameterized mailers are ready."
    assert_includes mail.text_part.body.decoded, "Typed RailsHx parameterized mailers are ready."
    assert_equal "Typed RailsHx parameterized mailers are ready.", mail.attachments["welcome.txt"].body.decoded
    assert_equal "text/csv", mail.attachments["welcome.csv"].mime_type
  end

  test "loads typed ActionMailer preview artifact" do
    mail = UserMailerPreview.new.welcome

    assert_equal "Welcome to typed RailsHx parameterized mail", mail.subject
    assert_equal ["preview@example.test"], mail.to
    assert_includes mail.html_part.body.decoded, "Previewed through typed RailsHx params."
    assert_includes mail.html_part.body.decoded, "Hello Preview Ada"
  end

  # \`static final lifecycle = { ... }\` of the Haxe mailer (haxe_ruby-5ef1.49).
  # The class macros are Rails' own: \`default\` sets the class defaults, the
  # private callbacks are in the action callback chain, \`only:\` keeps the
  # around callback off \`welcome\`, and the around callback yields, because
  # the action it wraps builds the message.
  test "typed lifecycle declarations are Rails callbacks and defaults" do
    assert_equal "team@example.test", UserMailer.default[:from]
    assert_equal "reply@example.test", UserMailer.default[:reply_to]
    callbacks = UserMailer._process_action_callbacks.map { |callback| [callback.kind, callback.filter] }
    assert_equal [[:before, :attach_terms], [:around, :instrument_action]], callbacks

    events = []
    subscriber = ActiveSupport::Notifications.subscribe("mail_action.user_mailer") do |_name, _start, _finish, _id, payload|
      events << payload
    end
    begin
      plain = UserMailer.welcome("reader@example.test", "Ada", "Typed RailsHx mailers are ready.")
      assert_equal ["team@example.test"], plain.from
      assert_equal ["reply@example.test"], plain.reply_to
      assert_equal "Typed RailsHx mail terms.", plain.attachments["terms.txt"].body.decoded
      assert_empty events

      parameterized = UserMailer.with(email: "reader@example.test", name: "Ada", message: "Around").welcome_from_params
      assert_equal "Welcome to typed RailsHx parameterized mail", parameterized.subject
      assert_equal ["team@example.test"], parameterized.from
      assert_equal "Typed RailsHx mail terms.", parameterized.attachments["terms.txt"].body.decoded
      assert_equal [{action: "welcome_from_params"}], events
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end
  end

  # A private Haxe method is a private Ruby method. Rails sends mail through a
  # call on the mailer class, which runs any name in the action list, and lists
  # every public preview method as a preview page.
  test "private Haxe helpers are neither mail actions nor previews" do
    assert_equal %w[welcome welcome_from_params], UserMailer.action_methods.to_a.sort
    assert_not UserMailer.respond_to?(:attach_welcome_files)
    assert_raises(NoMethodError) { UserMailer.attach_welcome_files("Ada", "Typed") }
    assert_equal %w[welcome], UserMailerPreview.emails
  end
end
`);

  writeFile("test/mailers/alert_mailer_test.rb", `require "test_helper"

# Delivery callbacks, rescue_from, computed defaults, and mailViews of
# AlertMailer (haxe_ruby-5ef1.50).
class AlertMailerTest < ActiveSupport::TestCase
  setup do
    ActionMailer::Base.deliveries.clear
    AlertMailer.events.clear
  end

  def alert(email: "reader@example.test", account: "acme")
    AlertMailer.with(email: email, account: account)
  end

  test "Rails computes a default for each message" do
    assert_equal ["acme@example.test"], alert.warn.from
    assert_equal ["other@example.test"], alert(account: "other").warn.from
    assert_equal ["support@example.test"], alert.warn.reply_to
    # A value of the action wins.
    assert_equal ["plain@example.test"], alert.plain.from
  end

  test "mailViews gives each part its own locals" do
    mail = alert.warn
    assert_includes mail.html_part.body.decoded, "<p>acme warn</p>"
    assert_includes mail.text_part.body.decoded, "Alert: acme"
    assert_equal "text/plain", alert.plain.mime_type
  end

  test "delivery callbacks run in the order of Rails" do
    alert.warn.deliver_now
    assert_equal ["start", "end", "sent warn"], AlertMailer.events
    assert_equal 1, ActionMailer::Base.deliveries.size
  end

  test "Callbacks.abort stops the delivery" do
    alert(email: "blocked@example.test").warn.deliver_now
    assert_equal ["blocked"], AlertMailer.events
    assert_empty ActionMailer::Base.deliveries
  end

  test "rescue_from handles an exception of the action and of the delivery" do
    alert.refused.deliver_now
    assert_includes AlertMailer.events, "refused no alerts for acme"
    assert_empty ActionMailer::Base.deliveries

    AlertMailer.events.clear
    mail = alert.warn
    mail.message.define_singleton_method(:deliver) { raise Net::ReadTimeout }
    mail.deliver_now
    assert_includes AlertMailer.events, "timeout"

    mail = alert.warn
    mail.message.define_singleton_method(:deliver) { raise ActiveRecord::RecordNotFound, "no account" }
    mail.deliver_now
    assert_includes AlertMailer.events, "missing no account"
  end

  test "the callbacks and handlers are not mail actions" do
    assert_equal %w[plain refused warn], AlertMailer.action_methods.to_a.sort
  end
end
`);

  writeFile("test/mailers/tally_mailer_test.rb", `require "test_helper"
require Rails.root.join("app/mailers/tally_mailer")

# The accessors of a private Haxe instance variable of a mailer are private
# Ruby methods (haxe_ruby-fj0j.43). Earlier releases declared them public, so
# ActionMailer listed product_name and product_name= as mail actions, and
# TallyMailer.product_name = "forged" built a message for the setter.
class TallyMailerTest < ActiveSupport::TestCase
  test "the accessors of a private variable are not mail actions" do
    assert_equal %w[receipt], TallyMailer.action_methods.to_a
    assert_not TallyMailer.respond_to?(:product_name=)
    assert_raises(NoMethodError) { TallyMailer.product_name = "forged" }
  end

  test "the mail action sets and reads the private variable on self" do
    mail = TallyMailer.receipt("reader@example.test")

    assert_equal "RailsHx receipt", mail.subject
    assert_equal ["reader@example.test"], mail.to
    assert_includes mail.body.decoded, "<p>Your RailsHx receipt.</p>"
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
  process.stdout.write(`[action-mailer] stage: ${name}\n`);
  return callback();
}

function assertRuntimeRubySupportsRails() {
  const rubyVersion = run("ruby", ["-e", "print RUBY_VERSION"], { allowFailure: true }).stdout.trim();
  if (!rubyAtLeast(rubyVersion, "3.3.0")) {
    console.error(`[action-mailer] REQUIRE_RAILS=1 requires Ruby >= 3.3.0 for the supported RailsHx runtime; current ruby is ${rubyVersion || "unknown"}.`);
    console.error("[action-mailer] Activate the repo .ruby-version Ruby before running npm run test:rails-runtime.");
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

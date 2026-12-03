#!/usr/bin/env node

// RailsHx literal-escaping contract smoke.
//
// A Haxe string literal must reach Ruby, ERB and HTML as inert text. The
// committed snapshots (test/snapshots/m1/rails_literal_escaping) show the
// escaped shapes. This smoke adds what a snapshot cannot show:
//   1. `ruby -c` accepts every generated Ruby file.
//   2. test/rails_literal_escaping/verify.rb renders the generated ERB (stdlib
//      ERB, and Erubi when installed) and evaluates the generated migration,
//      routes, model and test against recording stubs. Every string that Ruby
//      produces must equal the Haxe source text, every regex must keep the
//      Haxe pattern meaning, and no shell command may start.
//   3. Negative fixtures: a `@:railsTemplateAst` method with a statement before
//      its `return`, and a hand-built attribute or element with an unsafe name,
//      must fail to compile with the documented diagnostic.
//   4. Sinks that ERB escaping does not protect (script and style bodies,
//      javascript_tag content, on* handlers, URL attributes, link_to URLs,
//      unsanitized highlight) must reject a plain String expression, and the
//      allowed forms in views.AllowedSinkView must compile. verify.rb renders
//      that template to prove the SafeUrl.checked runtime allow-list.
//   5. Value expressions (views.TemplateExpressionView): a String `+` with an
//      Int, Bool, Float or null operand must render without a Ruby TypeError,
//      and `${H.javascriptTag(...)}` as a child must render the Rails helper.
//      A markup value or a call on a compile-time-only type inside a printed
//      expression must fail to compile.

const { existsSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "rails_literal_escaping");
const outputDir = join(root, "test", ".generated", "rails_literal_escaping");
const invalidOutputDir = join(root, "test", ".generated", "rails_literal_escaping_invalid_out");

rmSync(outputDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source for the literal-escaping smoke.");
}

compile(outputDir, { classPath: join(fixtureDir, "src_haxe"), main: "Main" });

const rubyFiles = [
  "app/controllers/notes_controller.rb",
  "app/lib/railshx/generated/main.rb",
  "app/models/hostile_account.rb",
  "config/routes.rb",
  "db/migrate/20260201000000_create_hostile_notes.rb",
  "test/generated/models/hostile_literal_haxe_test.rb",
  "run.rb",
];
for (const file of [
  ...rubyFiles,
  "app/views/hostile/_literals.html.erb",
  "app/views/hostile/_hand_built.html.erb",
  "app/views/hostile/_allowed_sinks.html.erb",
  "app/views/hostile/_expressions.html.erb",
]) {
  if (!existsSync(join(outputDir, file))) {
    fail(`Expected literal-escaping output file missing: ${file}`);
  }
}
for (const file of rubyFiles) {
  const syntax = run("ruby", ["-c", join(outputDir, file)]);
  if (syntax.status !== 0) {
    process.stdout.write(syntax.stdout);
    process.stderr.write(syntax.stderr);
    fail(`Generated Ruby has a syntax error: ${file}`);
  }
}

const verify = run("ruby", [join(fixtureDir, "verify.rb"), outputDir, join(fixtureDir, "expected.json")]);
process.stdout.write(verify.stdout);
process.stderr.write(verify.stderr);
if (verify.status !== 0) {
  fail("Generated RailsHx output did not keep Haxe string literals inert.");
}

for (const negative of [
  {
    main: "InvalidDroppedStatementMain",
    diagnostic: /@:railsTemplateAst method body must be a single `return` of HHX markup/,
    what: "a statement before the @:railsTemplateAst return",
  },
  {
    main: "InvalidAttributeNameMain",
    diagnostic: /HtmlAttr\.Static name must be a non-empty HTML name without whitespace/,
    what: "an unsafe hand-built attribute name",
  },
  {
    // `<` + a name that starts with `%` would open an ERB tag and run Ruby.
    main: "InvalidElementNameMain",
    diagnostic: /HtmlNode\.Element name must be a non-empty HTML name without whitespace, .* or `%`/,
    what: "a hand-built element name with `%`",
  },
  {
    main: "InvalidSinkScriptBodyMain",
    diagnostic: /Rails HHX <script> body accepts literal text only: .* wrong escaping for JavaScript\. .*data-\* attribute.*TrustedScript\.unchecked/,
    what: "an expression inside a <script> body",
  },
  {
    main: "InvalidSinkStyleBodyMain",
    diagnostic: /Rails HHX <style> body accepts literal text only: .* wrong escaping for CSS\. .*<stylesheet_link_tag>/,
    what: "an expression inside a <style> body",
  },
  {
    main: "InvalidSinkJavascriptTagContentMain",
    diagnostic: /Rails HHX <javascript_tag> content must be a string literal or a rails\.action_view\.TrustedScript: .*TrustedScript\.unchecked/,
    what: "a String expression as javascript_tag content",
  },
  {
    main: "InvalidSinkEventHandlerMain",
    diagnostic: /Rails HHX event-handler attribute "onclick" must be a string literal or a rails\.action_view\.TrustedScript: .*TrustedScript\.unchecked/,
    what: "a String expression in an on* handler",
  },
  {
    main: "InvalidSinkHrefExpressionMain",
    diagnostic: /Rails HHX URL attribute "href" cannot take an arbitrary String expression: .*route helper.*SafeUrl\.checked\(value\).*SafeUrl\.unchecked\(value\)/,
    what: "a String expression in href",
  },
  {
    // Case, leading space and an embedded tab do not hide the scheme.
    main: "InvalidSinkLiteralScriptUrlMain",
    diagnostic: /Rails HHX URL attribute "href" must not use the "javascript:" scheme/,
    what: "a literal javascript: URL",
  },
  {
    main: "InvalidSinkCharacterReferenceUrlMain",
    diagnostic: /Rails HHX URL attribute "href" must not use a character reference before the URL scheme or path/,
    what: "a character reference that spells a URL scheme",
  },
  {
    main: "InvalidSinkLinkToUrlMain",
    diagnostic: /Rails HHX <link_to> url cannot take an arbitrary String expression: .*SafeUrl\.checked\(value\)/,
    what: "a String expression as the link_to URL",
  },
  {
    main: "InvalidSinkHighlightUnsanitizedMain",
    diagnostic: /Rails HHX <highlight> sanitize may only be turned off for a string literal text/,
    what: "highlight with sanitize off and a String expression",
  },
  {
    // View-local markup helpers are lowered into the same ERB.
    main: "InvalidSinkHelperFormActionMain",
    diagnostic: /Rails HHX URL attribute "action" cannot take an arbitrary String expression/,
    what: "a String expression in a form action inside a view-local helper",
  },
  {
    // Printing a concatenation as one interpolated string keeps the URL rule.
    main: "InvalidSinkHrefConcatMain",
    diagnostic: /Rails HHX URL attribute "href" cannot take an arbitrary String expression/,
    what: "a concatenation that starts with user data in href",
  },
  {
    main: "InvalidExpressionMarkupValueMain",
    diagnostic: /Rails HHX cannot print HtmlNode\.JavascriptTag \(H\.javascriptTag\) inside a text or attribute expression: .*Write it as child markup/,
    what: "an H.* markup call inside an attribute expression",
  },
  {
    main: "InvalidExpressionNoEmitCallMain",
    diagnostic: /Rails HHX cannot print the call views\.CompileTimeLabels\.label inside a template expression: the type is compile-time-only \(@:rubyNoEmit\).*static view helper/,
    what: "a static call on a compile-time-only type inside a template expression",
  },
]) {
  const result = compile(invalidOutputDir, {
    classPath: join(fixtureDir, "invalid_src"),
    main: negative.main,
    allowFailure: true,
  });
  if (result.status === 0) {
    fail(`Expected ${negative.what} to fail compilation.`);
  }
  if (!negative.diagnostic.test(result.stderr + result.stdout)) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`Compilation of ${negative.what} failed for an unexpected reason.`);
  }
}

console.log("[rails-literal-escaping] OK");

function compile(targetDir, options) {
  const result = run("haxe", [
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
    "-main",
    options.main,
  ]);
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function run(command, args) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8" });
  if (result.error) {
    fail(`${command} failed to start: ${result.error.message}`);
  }
  return result;
}

function fail(message) {
  console.error(`[rails-literal-escaping] ${message}`);
  process.exit(1);
}

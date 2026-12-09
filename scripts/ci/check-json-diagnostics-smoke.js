#!/usr/bin/env node
// Runs the real `rake hxruby:check FORMAT=json` against the real compiler
// (haxe_ruby-5ef1.16). The unit test (test/diagnostics_test.rb) owns the
// parser with a fake `haxe`; this proves that the text of Haxe 4.3 and of the
// RailsHx compiler still has the shape that the parser and the code table
// know, which no snapshot can show.
//
// Each case checks that standard output is exactly one JSON line, that the
// document matches docs/hxruby-diagnostics.schema.json, and the fields below:
//
//   1. a passing build: `ok` is true and the list is empty;
//   2. a compiled file edited by hand: RHX1001 with the file;
//   3. a missing route helper: the Haxe type error with its position, the
//      hint and RHX3001, the same in the default and the `pretty` format;
//   4. a coded compiler message: RHX2008, with the tag out of the message;
//   5. a hand-written file at a compiler output path: RHX2020 and RHX2021.

const { spawnSync } = require("node:child_process");
const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");
const workRoot = join(root, "test", ".generated", "check_json_diagnostics");
const schemaPath = join(root, "docs", "hxruby-diagnostics.schema.json");
const reflaxeSrc = [join(root, "vendor", "reflaxe", "src"), join(root, "..", "reflaxe", "src")]
  .find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));

function fail(message, result) {
  console.error(`[check-json-diagnostics] ${message}`);
  if (result) {
    process.stderr.write(`--- stdout ---\n${result.stdout ?? ""}\n--- stderr ---\n${result.stderr ?? ""}\n`);
  }
  process.exit(1);
}

if (!reflaxeSrc) fail("Unable to find the vendored Reflaxe source.");

const routesSource = [
  "package routes;",
  "",
  "class Routes {",
  "\tpublic static function todosPath():String {",
  "\t\treturn \"/todos\";",
  "\t}",
  "}",
  "",
].join("\n");

const mains = {
  passing: [
    "class Main {",
    "\tstatic function main() {",
    "\t\tSys.println(routes.Routes.todosPath());",
    "\t}",
    "}",
    "",
  ],
  missingRoute: [
    "class Main {",
    "\tstatic function main() {",
    "\t\tSys.println(routes.Routes.missingPath());",
    "\t}",
    "}",
    "",
  ],
  viewWithoutTemplate: [
    "import rails.action_view.Template;",
    "",
    "class Main {",
    "\tstatic function main() {",
    "\t\tvar template = Template.of(Main);",
    "\t\tSys.println(template != null);",
    "\t}",
    "}",
    "",
  ],
};

function freshApp(name) {
  const appDir = join(workRoot, name);
  rmSync(appDir, { force: true, recursive: true });
  mkdirSync(join(appDir, "src_haxe", "routes"), { recursive: true });
  writeFileSync(join(appDir, "Rakefile"), 'require "hxruby/tasks"\n');
  writeFileSync(join(appDir, "src_haxe", "routes", "Routes.hx"), routesSource);
  return appDir;
}

function writeBuild(appDir, main, extraLines = []) {
  writeFileSync(join(appDir, "src_haxe", "Main.hx"), mains[main].join("\n"));
  writeFileSync(join(appDir, "build.hxml"), [
    "-D ruby_output=.",
    "-D reflaxe_runtime",
    "-D reflaxe_ruby_rails",
    `-cp ${join(root, "src")}`,
    `-cp ${join(root, "std")}`,
    "-cp src_haxe",
    `-cp ${reflaxeSrc}`,
    "--macro reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro reflaxe.ruby.CompilerInit.Start()",
    "-main Main",
    ...extraLines,
    "",
  ].join("\n"));
}

// Runs the task and returns the checked document.
function check(appDir, label, expectedOk) {
  const result = spawnSync("ruby", ["-I", join(root, "lib"), "-S", "rake", "hxruby:check", "FORMAT=json"], {
    cwd: appDir,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  const lines = (result.stdout ?? "").split("\n").filter((line) => line.length > 0);
  if (lines.length !== 1) fail(`${label}: standard output must be one JSON line.`, result);
  let document;
  try {
    document = JSON.parse(lines[0]);
  } catch (error) {
    fail(`${label}: standard output is not JSON: ${error.message}`, result);
  }
  const validation = spawnSync("ruby", [join(root, "test", "support", "json_schema_subset.rb"), schemaPath], {
    encoding: "utf8",
    input: lines[0],
  });
  if (validation.status !== 0) fail(`${label}: the document does not match the schema:\n${validation.stderr}`, result);
  if (document.ok !== expectedOk || (result.status === 0) !== expectedOk) {
    fail(`${label}: expected ok=${expectedOk} with a matching exit status, got ok=${document.ok} and status ${result.status}.`, result);
  }
  if ((result.stderr ?? "").includes("rake aborted!")) fail(`${label}: the JSON format must not print the Rake trace.`, result);
  return { document, result };
}

function expectDiagnostic(label, run, expected) {
  const found = run.document.diagnostics.find((entry) => entry.code === expected.code);
  if (!found) fail(`${label}: no diagnostic has the code ${expected.code}.`, run.result);
  for (const [key, value] of Object.entries(expected)) {
    const actual = found[key];
    const matches = value instanceof RegExp ? typeof actual === "string" && value.test(actual) : actual === value;
    if (!matches) fail(`${label}: ${expected.code} has ${key}=${JSON.stringify(actual)}, expected ${value}.`, run.result);
  }
  return found;
}

rmSync(workRoot, { force: true, recursive: true });

// 1. A passing build.
const app = freshApp("app");
writeBuild(app, "passing");
const passing = check(app, "passing build", true);
if (passing.document.diagnostics.length !== 0) fail("passing build: expected no diagnostics.", passing.result);
if (!passing.result.stderr.includes("[hxruby:check] OK")) fail("passing build: the text of the task must go to the error stream.", passing.result);

// 2. A compiled file edited by hand.
const compiledPath = "app/lib/railshx/generated/main.rb";
const compiled = readFileSync(join(app, compiledPath), "utf8");
writeFileSync(join(app, compiledPath), `${compiled}# edited by hand\n`);
const drift = check(app, "edited compiled file", false);
expectDiagnostic("edited compiled file", drift, { code: "RHX1001", severity: "error", source: "hxruby", file: compiledPath });
writeFileSync(join(app, compiledPath), compiled);

// 3. A missing route helper, in both report formats.
const expectedRoute = {
  code: "RHX3001",
  severity: "error",
  source: "haxe",
  file: "src_haxe/Main.hx",
  line: 3,
  column: 29,
  endLine: 3,
  endColumn: 40,
  message: "Class<routes.Routes> has no field missingPath",
  hint: /^`missingPath` is not a route helper\..*bundle exec rake hxruby:gen:routes/,
};
writeBuild(app, "missingRoute");
const classic = check(app, "missing route helper", false);
expectDiagnostic("missing route helper", classic, expectedRoute);
writeBuild(app, "missingRoute", ["-D message.reporting=pretty"]);
const pretty = check(app, "missing route helper (pretty)", false);
expectDiagnostic("missing route helper (pretty)", pretty, expectedRoute);
if (JSON.stringify(classic.document) !== JSON.stringify(pretty.document)) {
  fail("The default and the pretty report format gave different documents.", pretty.result);
}

// 4. A coded compiler message.
writeBuild(app, "viewWithoutTemplate");
const coded = check(app, "coded compiler message", false);
const codedDiagnostic = expectDiagnostic("coded compiler message", coded, {
  code: "RHX2008",
  severity: "error",
  source: "haxe",
  file: "src_haxe/Main.hx",
  line: 5,
  message: /^Template\.of\/layout expects a class annotated with @:railsTemplate\("path"\)\./,
});
if (codedDiagnostic.message.includes("RHX")) fail("coded compiler message: the tag must not stay in the message.", coded.result);
if (!coded.result.stderr.includes("[RHX2008] Template.of/layout expects")) {
  fail("coded compiler message: the compiler text must carry the tag.", coded.result);
}

// 5. A hand-written file at a compiler output path.
const adopted = freshApp("unowned");
mkdirSync(join(adopted, "app", "lib", "railshx", "generated"), { recursive: true });
writeFileSync(join(adopted, compiledPath), "# hand-written\n");
writeBuild(adopted, "passing");
const refused = check(adopted, "unowned output file", false);
expectDiagnostic("unowned output file", refused, {
  code: "RHX2020",
  message: /^RailsHx refuses to overwrite non-owned Rails artifact app\/lib\/railshx\/generated\/main\.rb\./,
});
expectDiagnostic("unowned output file", refused, { code: "RHX2021", message: /^RailsHx output ownership check failed for 1 file\(s\)/ });
if (readFileSync(join(adopted, compiledPath), "utf8") !== "# hand-written\n") fail("unowned output file: the file was changed.");

rmSync(workRoot, { force: true, recursive: true });
console.log("[check-json-diagnostics] OK");

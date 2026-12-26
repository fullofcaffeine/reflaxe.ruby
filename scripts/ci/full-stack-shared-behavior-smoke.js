#!/usr/bin/env node

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { checkNegativeFixtures } = require("./lib/negative-fixtures");

const root = resolve(__dirname, "..", "..");
const exampleDir = join(root, "examples", "shared_domain");
const outputRoot = join(root, "test", ".generated", "full_stack_shared_behavior");
// The Ruby side runs under both public profiles. test/example-contracts.json
// lists both for this example, and the README says that both print the same
// lines; this loop is what makes those two statements true. The earlier lane
// compiled `portable` only, with `-D no-utf16`. Nothing in the compiler or in
// this example reads that define (the output tree was byte-identical with and
// without it), so it is gone.
const rubyProfiles = ["ruby_first", "portable"];
const rubyOutputDirFor = (profile) => join(outputRoot, "ruby", profile);
const javascriptOutput = join(outputRoot, "javascript", "main.js");
// Genes writes the JavaScript of every RailsHx client, as ES modules.
const genesDir = join(outputRoot, "genes");
const genesOutput = join(genesDir, "main.js");
const expectedOutput = readFileSync(join(exampleDir, "expected.jsonl"), "utf8");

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

function fail(message) {
  console.error(`[full-stack-shared-behavior] ${message}`);
  process.exit(1);
}

function compileRuby(profile) {
  const result = compileRubyOnce("Main", rubyOutputDirFor(profile), profile);
  if (result.status !== 0) {
    reportHaxeFailure(result);
    fail(`Unable to compile the Ruby vector runner through Reflaxe (${profile}).`);
  }
}

// One Ruby compile of `mainClass`; the caller decides what a failure means.
function compileRubyOnce(mainClass, rubyOutputDir, profile) {
  const reflaxeSrc = reflaxeCandidates.find((candidate) => existsSync(join(candidate, "reflaxe", "ReflectCompiler.hx")));
  if (!reflaxeSrc) {
    fail("Unable to compile for Ruby; no Reflaxe candidate found.");
  }
  return run("haxe", [
    "-D",
    `ruby_output=${rubyOutputDir}`,
    "-D",
    `reflaxe_ruby_profile=${profile}`,
    "-D",
    "reflaxe_runtime",
    "-cp",
    join(root, "src"),
    "-cp",
    exampleDir,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    mainClass,
  ], { allowFailure: true });
}

function compileJavaScript() {
  run("haxe", javaScriptArgs("JavaScriptMain", javascriptOutput));
}

// The Genes options of examples/todoapp_rails/build-client.hxml that change the emitted code.
// The package.json makes Node read the `.js` files as ES modules, as a browser does.
function compileGenes() {
  mkdirSync(genesDir, { recursive: true });
  writeFileSync(join(genesDir, "package.json"), `${JSON.stringify({ type: "module" })}\n`);
  run("haxe", [
    "-lib",
    "genes",
    "--macro",
    "genes.Generator.use()",
    "--macro",
    "addMetadata('@:genes.disableNativeAccessors', 'haxe.Exception')",
    "-D",
    "js-unflatten",
    ...javaScriptArgs("JavaScriptMain", genesOutput),
  ]);
  if (!existsSync(genesOutput)) fail("Genes output is missing main.js.");
  if (!/^import .* from /m.test(readFileSync(genesOutput, "utf8"))) fail("Genes output is not an ES module.");
}

function javaScriptArgs(mainClass, output) {
  return [
    "-cp",
    exampleDir,
    "-main",
    mainClass,
    "-js",
    output,
    "-D",
    "js-es=6",
    "--dce=full",
  ];
}

// The README claims that a `switch` which forgets an error constructor fails
// to compile on both targets. Each file in examples/shared_domain/negative
// makes that mistake and must fail with the error it names, once through the
// Ruby compiler and once through the stock JavaScript target.
function checkNegativeFixturesOnBothTargets() {
  const fixtureDir = join(exampleDir, "negative");
  checkNegativeFixtures({
    label: "shared_domain (Ruby)",
    fixtureDir,
    outputRoot: join(outputRoot, "negative", "ruby"),
    compile: (mainClass, outputDir) => compileRubyOnce(mainClass, outputDir, "ruby_first"),
  });
  return checkNegativeFixtures({
    label: "shared_domain (JavaScript)",
    fixtureDir,
    outputRoot: join(outputRoot, "negative", "javascript"),
    compile: (mainClass, outputDir) => run("haxe", javaScriptArgs(mainClass, join(outputDir, "main.js")), { allowFailure: true }),
  });
}

function assertPortableSource() {
  const files = [join("domain", "TodoDraftContract.hx"), join("domain", "TodoDraftVectors.hx")];
  const forbidden = [
    [/(^|\W)Dynamic(\W|$)/m, "Dynamic"],
    [/(^|\W)Any(\W|$)/m, "Any"],
    [/Reflect\./, "Reflect"],
    [/(^|\W)cast(\W|$)/m, "cast"],
    [/(^|\W)untyped(\W|$)/m, "untyped"],
    [/__ruby__/, "raw Ruby"],
    [/#if\s+(ruby|js)\b/, "target conditional"],
    [/import\s+(ruby|rails|js)\./, "target-specific import"],
  ];

  for (const relative of files) {
    const source = readFileSync(join(exampleDir, relative), "utf8");
    for (const [pattern, label] of forbidden) {
      if (pattern.test(source)) {
        fail(`${relative} leaks ${label} into the shared contract.`);
      }
    }
  }
}

function assertOutput(label, actual) {
  if (actual !== expectedOutput) {
    console.error(`[full-stack-shared-behavior] ${label} output drifted from expected.jsonl.`);
    console.error(`expected: ${JSON.stringify(expectedOutput)}`);
    console.error(`actual:   ${JSON.stringify(actual)}`);
    process.exit(1);
  }
}

rmSync(outputRoot, { force: true, recursive: true });
assertPortableSource();
compileJavaScript();
if (!existsSync(javascriptOutput)) {
  fail("Generated JavaScript output is missing main.js.");
}
const javascriptOutputText = run("node", [javascriptOutput]).stdout;
assertOutput("JavaScript", javascriptOutputText);

compileGenes();
assertOutput("JavaScript (Genes)", run("node", [genesOutput]).stdout);

for (const profile of rubyProfiles) {
  compileRuby(profile);
  const rubyOutputDir = rubyOutputDirFor(profile);
  for (const file of ["run.rb", "main.rb", "domain/todo_draft_contract.rb", "haxe/json.rb"]) {
    if (!existsSync(join(rubyOutputDir, file))) {
      fail(`Generated Ruby output (${profile}) is missing ${file}.`);
    }
  }
  const rubyOutput = run("ruby", [join(rubyOutputDir, "run.rb")]).stdout;
  assertOutput(`Ruby (${profile})`, rubyOutput);
  if (rubyOutput !== javascriptOutputText) {
    fail(`Ruby and JavaScript outputs are not byte-identical (${profile}).`);
  }
}

const vectors = expectedOutput.trimEnd().split("\n").map((line) => JSON.parse(line));
if (vectors.length !== 7) {
  fail(`Expected seven common vectors, found ${vectors.length}.`);
}
const statuses = new Set(vectors.map((vector) => vector.result.status));
if (!statuses.has("accepted") || !statuses.has("rejected")) {
  fail("Common vectors must exercise both accepted and rejected results.");
}

const negativeCount = checkNegativeFixturesOnBothTargets();

console.log(`[full-stack-shared-behavior] OK: ${vectors.length} common vectors matched generated Ruby and JavaScript byte-for-byte; ${negativeCount} negative fixture(s) failed on both targets`);

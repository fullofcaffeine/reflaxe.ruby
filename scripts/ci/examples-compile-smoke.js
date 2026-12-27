#!/usr/bin/env node

const { existsSync, readdirSync, readFileSync, rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");
const outputRoot = join(root, "test", ".generated", "examples_compile");

// Examples that compile with `-D reflaxe_ruby_rails`. Keep this in step with
// the `defines` of the same case in scripts/ci/snapshot-harness.js: an example
// compiled here without the define its snapshot uses is a different program.
const railsExamples = new Set([
  "action_cable",
  "action_controller_params",
  "action_mailer",
  "active_job",
  "active_record_model",
  "active_storage",
  "components",
  "engine_plugin",
  "instrumentation",
  "rails_autoload",
  "rails_interop_app",
  "rails_test_adapters",
  "rails_routes_dsl",
  "todoapp_rails",
  "turbo_streams",
]);

const extraClassPaths = new Map([
  ["todoapp_rails", ["src"]],
]);

// Packages that an example owns but that its `Main` does not import, with one
// output file that proves the compile reached them. Rails loads a mailer
// preview by path, so no application code refers to it.
const includedPackages = new Map([
  ["action_mailer", { packages: ["previews"], expectedOutput: "test/mailers/previews/user_mailer_preview.rb" }],
]);

// Browser-side types that live in a Ruby example. They cannot be part of the
// Ruby compile, so each one is compiled with the stock JavaScript target and
// no `main`. The lane smoke of the example owns the generated-JS contract;
// this gate owns only "the example's client source still compiles".
const clientTypes = [
  { example: "action_cable", type: "client.TodosCableClient", expectedText: "subscriptions.create" },
];

const allowedProfiles = new Set(["ruby_first", "portable"]);

const packageJson = JSON.parse(readFileSync(join(root, "package.json"), "utf8"));
const exampleManifest = JSON.parse(readFileSync(join(root, "test", "example-contracts.json"), "utf8"));
const coverageContracts = new Map(exampleManifest.contracts.map((contract) => [contract.id, contract]));
const allowedTiers = new Set(["flagship-application", "capability-showcase", "compile-only-snippet"]);
const allowedSurfaces = new Set([
  "compiler-conformance",
  "ruby-runtime-stdlib",
  "ruby-native-gem-package",
  "upstream-provenance",
  "examples-downstream",
]);

rmSync(outputRoot, { force: true, recursive: true });

const reflaxeSrc = firstAvailableReflaxe();
if (!reflaxeSrc) {
  console.error("[examples-compile] Unable to run; no Reflaxe candidate found.");
  process.exit(1);
}

const examples = readdirSync(join(root, "examples"), { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map((entry) => entry.name)
  .filter((name) => hasExampleMain(name))
  .sort();

for (const example of examples) {
  assertExampleCoverage(example);
  compileExample(example, reflaxeSrc);
}

compileExampleClientBuilds();
compileExampleClientTypes();

console.log(`[examples-compile] OK (${examples.length} Haxe examples compiled, ${clientTypes.length + 1} client builds)`);

function firstAvailableReflaxe() {
  return reflaxeCandidates.find((candidate) => existsSync(join(candidate, "reflaxe", "ReflectCompiler.hx")));
}

function hasExampleMain(example) {
  const exampleDir = join(root, "examples", example);
  return existsSync(join(exampleDir, "Main.hx")) || existsSync(join(exampleDir, "src", "Main.hx"));
}

function assertExampleCoverage(example) {
  const contract = coverageContracts.get(example);
  if (!contract) {
    console.error(`[examples-compile] examples/${example} is missing an expected-output/test coverage contract.`);
    console.error("[examples-compile] Add it to test/example-contracts.json with an honest tier, surface, claim, proof levels, and command.");
    process.exit(1);
  }

  if (!allowedTiers.has(contract.tier) || !allowedSurfaces.has(contract.surface) || !contract.claim?.trim()) {
    console.error(`[examples-compile] examples/${example} has an invalid tier, product surface, or empty claim.`);
    process.exit(1);
  }

  // `profiles` names the profiles under which the contract's command proves
  // the claim. This gate compiles each example under the default profile only.
  if (!Array.isArray(contract.profiles) || contract.profiles.length === 0
    || contract.profiles.some((profile) => !allowedProfiles.has(profile))
    || new Set(contract.profiles).size !== contract.profiles.length) {
    console.error(`[examples-compile] examples/${example} must list its tested profiles, each once, from: ${[...allowedProfiles].join(", ")}.`);
    process.exit(1);
  }

  if (contract.tier === "compile-only-snippet" && contract.proves.some((level) => level !== "generation")) {
    console.error(`[examples-compile] compile-only examples/${example} cannot claim runtime, package, or downstream proof.`);
    process.exit(1);
  }

  if (contract.tier === "flagship-application"
    && (!contract.proves.includes("downstream-application") || !contract.proves.includes("browser-e2e"))) {
    console.error(`[examples-compile] flagship examples/${example} must own a real downstream application and browser proof.`);
    process.exit(1);
  }

  if (contract.evidence.includes("snapshot") && !existsSync(join(root, "test", "snapshots", "m1", example))) {
    console.error(`[examples-compile] examples/${example} declares snapshot coverage but has no test/snapshots/m1/${example} directory.`);
    process.exit(1);
  }

  if (contract.command && !packageJson.scripts?.[contract.command]) {
    console.error(`[examples-compile] examples/${example} declares ${contract.command}, but package.json does not define it.`);
    process.exit(1);
  }

  if (contract.command && !packageJson.scripts.test.includes(contract.command)) {
    console.error(`[examples-compile] examples/${example} declares ${contract.command}, but npm test does not run it.`);
    process.exit(1);
  }

  for (const command of contract.extendedCommands ?? []) {
    if (!packageJson.scripts?.[command]) {
      console.error(`[examples-compile] examples/${example} declares extended observer ${command}, but package.json does not define it.`);
      process.exit(1);
    }
  }

  const extendedProofOwners = new Map([
    ["browser-e2e", "test:todoapp-playwright"],
    ["production-build", "test:todoapp-production"],
  ]);
  for (const [proof, command] of extendedProofOwners) {
    if (contract.proves.includes(proof) && !contract.extendedCommands?.includes(command)) {
      console.error(`[examples-compile] examples/${example} claims ${proof} without naming its ${command} observer.`);
      process.exit(1);
    }
  }
}

function compileExample(example, reflaxeSrc) {
  const exampleDir = join(root, "examples", example);
  const args = [
    "-D",
    `ruby_output=${join(outputRoot, example)}`,
    "-D",
    "reflaxe_runtime",
  ];
  if (railsExamples.has(example)) {
    args.push("-D", "reflaxe_ruby_rails");
  }
  args.push(
    "-cp",
    join(root, "src"),
    "-cp",
    exampleDir,
  );
  for (const relative of extraClassPaths.get(example) ?? []) {
    args.push("-cp", join(exampleDir, relative));
  }
  args.push(
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
  );
  const included = includedPackages.get(example);
  for (const includedPackage of included?.packages ?? []) {
    args.push("--macro", `include("${includedPackage}")`);
  }
  args.push(...(example === "todoapp_rails" ? todoappSourcesArgs(join(exampleDir, "src")) : ["-main", "Main"]));

  const result = spawnSync("haxe", args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    console.error(`[examples-compile] Failed to compile examples/${example}`);
    process.exit(result.status ?? 1);
  }
  if (included && !existsSync(join(outputRoot, example, included.expectedOutput))) {
    console.error(`[examples-compile] examples/${example} did not write ${included.expectedOutput}; the included package ${included.packages.join(", ")} was not compiled.`);
    process.exit(1);
  }
}

function compileExampleClientTypes() {
  for (const { example, type, expectedText } of clientTypes) {
    const output = join(outputRoot, `${example}_client`, "client.js");
    const result = spawnSync("haxe", [
      "-cp",
      join(root, "std"),
      "-cp",
      join(root, "examples", example),
      type,
      "-js",
      output,
      "--dce=no",
    ], {
      cwd: root,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    if (result.status !== 0) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
      console.error(`[examples-compile] Failed to compile the browser client ${type} of examples/${example}`);
      process.exit(result.status ?? 1);
    }
    if (!existsSync(output) || !readFileSync(output, "utf8").includes(expectedText)) {
      console.error(`[examples-compile] The browser client ${type} of examples/${example} compiled, but ${output} does not contain ${JSON.stringify(expectedText)}.`);
      process.exit(1);
    }
  }
}

function compileExampleClientBuilds() {
  const clientBuilds = [
    join(root, "examples", "todoapp_rails", "build-client.hxml"),
  ].filter((path) => existsSync(path));

  for (const hxml of clientBuilds) {
    const result = spawnSync("haxe", [hxml], {
      cwd: root,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    if (result.status !== 0) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
      console.error(`[examples-compile] Failed to compile ${hxml}`);
      process.exit(result.status ?? 1);
    }
  }
}

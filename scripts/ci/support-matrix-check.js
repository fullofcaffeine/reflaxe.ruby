#!/usr/bin/env node

const assert = require("node:assert/strict");
const { readdirSync, readFileSync } = require("node:fs");
const yaml = require("js-yaml");

const matrix = JSON.parse(readFileSync("lib/hxruby/support_matrix.json", "utf8"));
const packageJson = JSON.parse(readFileSync("package.json", "utf8"));
const ci = yaml.load(readFileSync(".github/workflows/ci.yml", "utf8"));
const repair = yaml.load(readFileSync(".github/workflows/release-repair.yml", "utf8"));
const gemspec = readFileSync("hxruby.gemspec", "utf8");
const migrationParser = readFileSync("lib/hxruby/generators/migration_parser.rb", "utf8");
const migrationParserProfile = readFileSync("lib/hxruby/generators/migration_parser_profile.rb", "utf8");
const railsComponentRuntime = readFileSync("scripts/ci/rails-component-runtime.js", "utf8");
const rubyVersion = readFileSync(".ruby-version", "utf8").trim();
const readme = readFileSync("README.md", "utf8");
const compatibilityDocs = readFileSync("docs/compatibility-matrix.md", "utf8");
const gettingStarted = readFileSync("docs/getting-started.md", "utf8");
const productionReadiness = readFileSync("docs/railshx-production-readiness.md", "utf8");
const todoPlaywright = readFileSync("scripts/ci/todoapp-playwright.js", "utf8");
const todoProduction = readFileSync("scripts/rails/todoapp.js", "utf8");
const todoLock = readFileSync("examples/todoapp_rails/build/rails/Gemfile.lock", "utf8");

function step(job, name) {
  const found = job.steps.find((candidate) => candidate.name === name);
  assert(found, `workflow step missing: ${name}`);
  return found;
}

// SUPPORT_MATRIX_TODAY rehearses a future date so that a retirement message can
// be read before its deadline. It can only move the date forward: an earlier
// date would hide an expired support claim, so it is rejected.
function effectiveToday() {
  const actual = new Date().toISOString().slice(0, 10);
  const rehearsal = process.env.SUPPORT_MATRIX_TODAY;
  if (rehearsal == null || rehearsal === "") return actual;
  assert.match(rehearsal, /^\d{4}-\d{2}-\d{2}$/, "SUPPORT_MATRIX_TODAY must be a YYYY-MM-DD date");
  assert(rehearsal >= actual, `SUPPORT_MATRIX_TODAY (${rehearsal}) must not be earlier than today (${actual})`);
  return rehearsal;
}

function daysBetween(from, to) {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000);
}

const RETIREMENT_GUIDE = "docs/compatibility-matrix.md#lifecycle-retirement";
const RETIREMENT_NOTICE_DAYS = 90;
const today = effectiveToday();
const expired = [];
const expiringSoon = [];

// A support claim is valid through its end date. After that date the check
// fails and names the entries to remove; inside the notice window it passes and
// prints the same list as a warning.
function checkSupportWindow(label, date, removals) {
  const lines = [`${label}: support ends on ${date}.`, ...removals.map((removal) => `  - ${removal}`)];
  if (today > date) {
    expired.push(lines.join("\n"));
  } else if (daysBetween(today, date) <= RETIREMENT_NOTICE_DAYS) {
    expiringSoon.push(lines.join("\n"));
  }
}

assert.equal(matrix.schemaVersion, 1, "support matrix schema version must be explicit");
assert.equal(matrix.maturity.rubyhx, "stable 1.x", "RubyHx maturity must match the approved stable contract");
assert.equal(matrix.maturity.railshx, "stable 1.x", "RailsHx maturity must match the approved stable contract");
assert.equal(matrix.railsHx.status, "stable", "RailsHx status must match the approved stable contract");
assert.deepEqual(matrix.railsHx.fixtureDependencyRequirements, [">= 7.0"]);
const rubyBranchVersions = matrix.ruby.branches.map((branch) => branch.version);
assert.deepEqual(matrix.ruby.ciBranches, rubyBranchVersions, "every supported Ruby branch must have a CI lane");
assert.equal(matrix.ruby.minimumVersion, rubyBranchVersions[0], "the Ruby minimum must be the oldest supported branch");
assert.deepEqual(matrix.migrationParser, {
  gem: "prism",
  version: "1.9.0",
  rubySyntaxVersion: "3.3",
  parserIdentity: "railshx-migration-prism-v1",
  catalogIdentity: "railshx-migration-catalog-v1",
  loading: "lazy",
  gemDependency: "application-opt-in",
});
assert.deepEqual(ci.jobs.test.strategy.matrix.ruby_version, matrix.ruby.ciBranches);
assert.deepEqual(ci.jobs["rails-runtime"].strategy.matrix.ruby_version, matrix.ruby.ciBranches);
assert.deepEqual(
  matrix.railsHx.verifiedRuntime.rubyBranches,
  matrix.ruby.ciBranches,
  "Rails runtime evidence must cover every supported Ruby branch",
);
assert(!matrix.ruby.ciBranches.includes("3.2"), "EOL Ruby 3.2 must not remain in CI");

assert.equal(ci.env.NODE_VERSION, matrix.node.currentTestedVersion);
assert.equal(ci.env.NPM_VERSION, matrix.node.releaseNpmVersion);
assert.equal(ci.env.HAXE_VERSION, matrix.haxe.ciVersion);
for (const [name, job] of Object.entries(ci.jobs)) {
  assert.equal(job["runs-on"], matrix.canonicalPlatform.runner, `${name} runner must match the canonical platform`);
}
const nodeCiVersions = matrix.node.ciVersions.map((entry) => entry.version);
const nodeLineVersions = matrix.node.lines.map((line) => line.version);
const nodeCompatibility = ci.jobs["node-compatibility"];
assert.deepEqual(
  nodeCompatibility.strategy.matrix.node_version,
  nodeCiVersions,
  "the Node.js compatibility lane must run exactly the versions the support matrix lists",
);
for (const required of [matrix.node.minimumVersion, matrix.node.currentTestedVersion, matrix.node.releaseVersion]) {
  assert(nodeCiVersions.includes(required), `Node.js ${required} must have a compatibility lane`);
}
assert.deepEqual(
  [...new Set(nodeCiVersions.map((version) => version.split(".")[0]))],
  nodeLineVersions,
  "every supported Node.js line needs a compatibility lane, and every lane needs a supported line",
);
const nodeCompatibilityRun = step(nodeCompatibility, "Verify Node.js and npm compatibility").run;
for (const { version, npmVersion } of matrix.node.ciVersions) {
  assert(
    nodeCompatibilityRun.includes(`${version}) test "$(npm --version)" = "${npmVersion}" ;;`),
    `the Node.js ${version} lane must verify its bundled npm ${npmVersion}`,
  );
}
assert.equal(
  matrix.node.ciVersions.find((entry) => entry.version === matrix.node.releaseVersion).npmVersion,
  matrix.node.releaseNpmVersion,
  "the release npm must be the one the release Node.js lane verifies",
);
// Dependency ranges stay forward-permissive: the engines floor is the tested
// minimum, and doctor warns about a Node.js line that no lane exercises.
assert.equal(matrix.node.supportedRange, `>=${matrix.node.minimumVersion}`);

const release = ci.jobs.release;
assert.equal(step(release, "Setup exact Node.js").with["node-version"], matrix.node.releaseVersion);
assert.equal(step(release, "Setup exact Ruby and RubyGems").with["ruby-version"], matrix.ruby.releaseVersion);
assert.equal(
  step(release, "Setup exact Ruby and RubyGems").with.rubygems,
  matrix.ruby.releaseRubyGemsVersion,
);
assert.equal(
  step(repair.jobs.repair, "Setup exact Node.js without executable cache restore").with["node-version"],
  matrix.node.releaseVersion,
);
assert.equal(step(repair.jobs.repair, "Setup exact Ruby and RubyGems").with["ruby-version"], matrix.ruby.releaseVersion);
assert.equal(
  step(repair.jobs.repair, "Setup exact Ruby and RubyGems").with.rubygems,
  matrix.ruby.releaseRubyGemsVersion,
);
// The versions that the migration claim names are the service images of its job.
for (const [database, version] of Object.entries(matrix.runtimeEvidence.databases.migrationsOnly)) {
  const { image } = ci.jobs["migration-databases"].services[database];
  assert.match(image, /^[a-z]+:[0-9.]+@sha256:[0-9a-f]{64}$/, `${database} image must be pinned by digest`);
  assert.equal(image.slice(image.indexOf(":") + 1, image.indexOf("@")), version, `${database} image and support matrix differ`);
}
checkMigrationClaims();
const representativeRuby = matrix.railsHx.verifiedRuntime.browserAndProductionRepresentativeRubyBranch;
// The browser and production lanes run on one Ruby branch only. A transitional
// branch must not own them, or its retirement would leave both lanes untested.
assert.equal(
  matrix.ruby.branches.find((branch) => branch.version === representativeRuby)?.status,
  "primary",
  "the browser and production lanes must run on a primary Ruby branch",
);
assert.equal(step(ci.jobs["rails-browser"], "Setup Ruby").with["ruby-version"], representativeRuby);
assert.equal(step(ci.jobs["rails-production"], "Setup Ruby").with["ruby-version"], representativeRuby);
assert(step(ci.jobs["rails-browser"], "Install Playwright Chromium").run.includes("chromium"));

assert.equal(packageJson.packageManager, `npm@${matrix.node.releaseNpmVersion}`);
assert.equal(packageJson.engines.node, matrix.node.supportedRange);
assert.equal(packageJson.engines.npm, matrix.node.npmSupportedRange);
assert.equal(rubyVersion, matrix.ruby.releaseVersion);
assert(gemspec.includes(`spec.required_ruby_version = ">= ${matrix.ruby.minimumVersion}"`));
// Dependency ranges stay forward-permissive: the gem declares no prism
// dependency, and the parser enforces its exact version only when it runs.
assert(!/add(?:_runtime)?_dependency/.test(gemspec), "hxruby.gemspec must not declare runtime dependencies");
assert(
  migrationParserProfile.includes(`PRISM_VERSION = "${matrix.migrationParser.version}"`),
  "parser profile must name the exact Prism version",
);
assert(
  migrationParser.includes('gem "prism", "= #{MigrationParserProfile::PRISM_VERSION}"') &&
    migrationParser.includes("Prism::VERSION == MigrationParserProfile::PRISM_VERSION"),
  "parser must enforce the exact Prism version when it loads Prism",
);
assert(
  railsComponentRuntime.includes('`gem "prism", "${supportMatrix.migrationParser.version}"`'),
  "Rails component runtime bundle must add the opt-in parser gem explicitly",
);
assert(
  compatibilityDocs.includes("opt-in development dependency"),
  "compatibility docs must describe Prism as an opt-in development dependency",
);
assert(
  step(ci.jobs.test, "Install exact Rails migration parser").run.includes(
    `gem install prism --version ${matrix.migrationParser.version} --no-document`,
  ),
  "full Ruby matrix must install the exact migration parser",
);

for (const branch of matrix.ruby.branches) {
  assert(compatibilityDocs.includes(`\`${branch.version}\``), `compatibility docs missing Ruby ${branch.version}`);
  const next = rubyBranchVersions[rubyBranchVersions.indexOf(branch.version) + 1] ?? "the next supported branch";
  checkSupportWindow(`Ruby ${branch.version}`, branch.supportEndsOn, [
    `lib/hxruby/support_matrix.json: remove "${branch.version}" from ruby.branches, ruby.ciBranches, and railsHx.verifiedRuntime.rubyBranches; set ruby.minimumVersion to "${next}"; add a ruby.knownUnsupported entry`,
    `.github/workflows/ci.yml: remove "${branch.version}" from the ruby_version matrix of the test and rails-runtime jobs`,
    `hxruby.gemspec: set required_ruby_version to ">= ${next}"`,
    `lib/hxruby/stdlib_coverage.json, test/support_matrix_test.rb, and the support docs: follow ${RETIREMENT_GUIDE}`,
  ]);
}
for (const line of matrix.node.lines) {
  assert(compatibilityDocs.includes(`Node ${line.version}`), `compatibility docs missing Node ${line.version}`);
  checkSupportWindow(`Node.js ${line.version}`, line.supportEndsOn, [
    `lib/hxruby/support_matrix.json: remove line "${line.version}" from node.lines and its patches from node.ciVersions; move node.minimumVersion, node.supportedRange, node.currentTestedVersion, node.releaseVersion, and the npm fields to a supported line`,
    `.github/workflows/ci.yml and release-repair.yml: remove the ${line.version}.x entries from the node-compatibility matrix and its npm case; move NODE_VERSION, NPM_VERSION, and the exact release pins`,
    `package.json and package-lock.json: raise engines and packageManager`,
    `scripts/ci/release-workflow-check.js, the release docs, and the support docs: follow ${RETIREMENT_GUIDE}`,
  ]);
}
checkSupportWindow(
  `Rails ${matrix.railsHx.verifiedRuntime.railsVersion} stable evidence`,
  matrix.railsHx.verifiedRuntime.upstreamSecuritySupportEndsOn,
  [`move the verified Rails line and the reference lock to a line with upstream security support; see ${RETIREMENT_GUIDE}`],
);

assert(compatibilityDocs.includes(`\`${matrix.node.minimumVersion}\``));
for (const version of nodeCiVersions) {
  assert(compatibilityDocs.includes(`\`${version}\``), `compatibility docs missing Node.js ${version}`);
}
assert(compatibilityDocs.includes(`\`${matrix.railsHx.verifiedRuntime.railsVersion}\``));
assert(compatibilityDocs.includes(`\`${matrix.railsHx.verifiedRuntime.railsLine}\``));
assert(compatibilityDocs.includes("lib/hxruby/support_matrix.json"));
for (const [name, document] of Object.entries({ readme, gettingStarted, productionReadiness })) {
  assert(document.includes(`Haxe \`${matrix.haxe.ciVersion}\``), `${name} missing exact Haxe support`);
  assert(document.includes(`MRI Ruby \`${matrix.ruby.minimumVersion}\``), `${name} missing supported MRI branches`);
  assert(
    document.includes(`Rails \`${matrix.railsHx.verifiedRuntime.railsLine}\``),
    `${name} missing supported Rails line`,
  );
}
assert(productionReadiness.includes(matrix.railsHx.verifiedRuntime.railsVersion), "productionReadiness missing verified Rails runtime");
for (const [name, entrypoint] of Object.entries({ todoPlaywright, todoProduction })) {
  assert(entrypoint.includes("support_matrix.json"), `${name} must enforce the machine support matrix`);
  assert(entrypoint.includes("supportMatrix.ruby.minimumVersion"), `${name} must enforce the Ruby minimum`);
}
assert(todoLock.includes(`rails (${matrix.railsHx.verifiedRuntime.railsVersion})`));
assert(todoLock.includes("sqlite3 ("), "reference runtime lock must retain the verified SQLite adapter");
assert(todoLock.includes(`prism (${matrix.migrationParser.version})`), "reference runtime lock must retain exact Prism");

if (expiringSoon.length > 0) {
  console.warn(
    `[support-matrix] WARNING: support ends within ${RETIREMENT_NOTICE_DAYS} days. Retire these entries before the date, or this check will fail:\n${expiringSoon.join("\n")}`,
  );
}
if (expired.length > 0) {
  console.error(
    `[support-matrix] FAILED (${today}): support has ended for the entries below. Remove each one as listed, following ${RETIREMENT_GUIDE}:\n${expired.join("\n")}`,
  );
  process.exit(1);
}

console.log("[support-matrix] OK: machine contract, CI, packages, docs, and support dates agree");

// The public claims about databases and migration adoption, against the evidence in
// the support matrix, the parser, and the CI job.
function checkMigrationClaims() {
  const authority = readFileSync("docs/railshx-migration-adoption-authority.md", "utf8");
  const databases = matrix.runtimeEvidence.databases;
  const labels = { postgresql: "PostgreSQL", mysql: "MySQL" };
  assert.deepEqual(databases.verified, ["sqlite3"], "a database with full runtime evidence needs a Rails runtime lane and new claims");
  assert.deepEqual(Object.keys(databases.migrationsOnly).sort(), Object.keys(labels).sort(), "each migration database needs a label here");

  // A version in a public text is the tested version.
  const documents = ["README.md", ...readdirSync("docs").filter((name) => name.endsWith(".md")).map((name) => `docs/${name}`)];
  for (const path of documents) {
    const text = readFileSync(path, "utf8");
    for (const [database, label] of Object.entries(labels)) {
      for (const [claim, version] of text.matchAll(new RegExp(`\\b${label}\\s+\`?(\\d+(?:\\.\\d+)*)`, "g"))) {
        assert.equal(version, databases.migrationsOnly[database], `${path} says "${claim}", but the tested version is ${databases.migrationsOnly[database]}`);
      }
    }
    const broad = text.match(/\b(?:any|all|every|unrestricted) (?:existing )?Rails migrations? (?:is|are|can be) (?:supported|imported|adopted|translated)/i);
    assert(!broad, `${path} claims "${broad?.[0]}", but adoption reads only its closed catalog`);
  }
  for (const [name, text] of Object.entries({ readme, compatibilityDocs })) {
    assert(/PostgreSQL[^\n]*MySQL[^\n]*(?:except migrations|Verified for migrations only)/.test(text), `${name} must limit PostgreSQL and MySQL to migrations`);
  }

  // One adapter profile for each tested database, with the tested Rails version.
  const profiles = authority.split("\n").filter((line) => line.startsWith("| ActiveRecord migration "));
  const rails = `Rails/ActiveRecord ${matrix.railsHx.verifiedRuntime.railsVersion}`;
  assert.equal(profiles.length, databases.verified.length + Object.keys(labels).length, "the authority document needs one profile for each tested database");
  for (const name of ["`sqlite3` gem", ...Object.entries(labels).map(([database, label]) => `${label} ${databases.migrationsOnly[database]},`)]) {
    const profile = profiles.find((line) => line.includes(name));
    assert(profile?.includes(rails), `the authority document needs a profile with ${rails} and ${name}`);
    assert(profile.includes("qualified for the parity fixtures only"), `the profile with ${name} must be limited to the parity fixtures`);
  }
  assert(authority.includes("RailsHx must never load, require, evaluate, or run the selected file"), "the authority document must state the no-execution rule");

  // The table of rejected Ruby has each code of the parser, and no other code.
  const codes = [
    ...migrationParser.matchAll(/(?:reject_location!|reject_without_location!|\bdiagnostic)\(\s*"([a-z_]+)"/g),
    ...migrationParser.matchAll(/^\s*[A-Z_]+:\s*\[\s*"([a-z_]+)"/gm),
  ].map(([, code]) => code);
  const table = authority.slice(authority.indexOf("| Code | The file has |")).split("\n\n")[0];
  const documented = [...table.matchAll(/^\| `([a-z_]+)` \|/gm)].map(([, code]) => code);
  assert.deepEqual([...documented].sort(), [...new Set(codes)].sort(), "the authority document must list each rejection code of the migration parser");
}

#!/usr/bin/env node

"use strict";

/**
 * Self-check of the CI test shards (`npm run test:test-shards`).
 *
 * It proves four things, each with a negative case so that the check itself
 * can fail:
 *   1. scripts/ci/test-shards.json lists exactly the lanes of `npm test`, in
 *      order, and every Ruby-sensitive lane is in a shard that covers every
 *      CI Ruby branch.
 *   2. The `test` job matrix in .github/workflows/ci.yml, expanded with
 *      GitHub's rules, runs each shard on the Ruby lines its coverage names:
 *      every support-matrix CI branch, or one primary branch.
 *   3. The `test` job runs each leg through scripts/ci/run-test-shard.js.
 *   4. A serial run stops at the first failure. A parallel run finishes all
 *      lanes. Both report failure and refuse a manifest that differs from `npm test`.
 */

const assert = require("node:assert/strict");
const { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { tmpdir } = require("node:os");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const yaml = require("js-yaml");
const { manifestRelativePath, planLanes, validateManifest } = require("./run-test-shard.js");

const root = resolve(__dirname, "..", "..");
const runnerPath = join(root, "scripts", "ci", "run-test-shard.js");
const packageJson = JSON.parse(readFileSync(join(root, "package.json"), "utf8"));
const manifest = JSON.parse(readFileSync(join(root, manifestRelativePath), "utf8"));
const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
const ci = yaml.load(readFileSync(join(root, ".github", "workflows", "ci.yml"), "utf8"));
const runnerCommand = 'node scripts/ci/run-test-shard.js --shard "${{ matrix.shard }}"';

const clone = (value) => JSON.parse(JSON.stringify(value));

function expectErrors(label, mutatedManifest, mutatedPackage, pattern) {
  const errors = validateManifest(mutatedManifest, mutatedPackage);
  assert(errors.some((error) => pattern.test(error)), `${label}: expected an error matching ${pattern}, got ${JSON.stringify(errors)}`);
}

/**
 * Expand a GitHub Actions matrix into its legs. The rules follow the GitHub
 * documentation for `jobs.<job_id>.strategy.matrix`: the cross product of the
 * base keys, minus every combination an `exclude` entry matches; then each
 * `include` entry is merged into every combination whose original values it
 * does not overwrite (it may overwrite values an earlier include added), and
 * an entry that fits no combination becomes a new leg.
 */
function expandMatrix(matrix) {
  const keys = Object.keys(matrix).filter((key) => key !== "include" && key !== "exclude");
  let legs = [{}];
  for (const key of keys) {
    assert(Array.isArray(matrix[key]), `matrix key ${key} must be a literal list`);
    legs = legs.flatMap((leg) => matrix[key].map((value) => ({ ...leg, [key]: value })));
  }
  if (keys.length === 0) legs = [];
  const excludes = matrix.exclude ?? [];
  legs = legs.filter((leg) => !excludes.some((exclude) => Object.entries(exclude).every(([key, value]) => leg[key] === value)));
  const originals = legs.map((leg) => ({ ...leg }));
  for (const entry of matrix.include ?? []) {
    let merged = false;
    legs.forEach((leg, index) => {
      if (index >= originals.length) return;
      const fits = Object.entries(entry).every(([key, value]) => !(key in originals[index]) || originals[index][key] === value);
      if (fits) {
        Object.assign(leg, entry);
        merged = true;
      }
    });
    if (!merged) legs.push({ ...entry });
  }
  return legs;
}

/** Return every reason why the expanded legs do not run each shard where its coverage says. */
function coverageErrors(shards, legs, matrixInfo) {
  const errors = [];
  const ciBranches = matrixInfo.ruby.ciBranches;
  const primary = new Set(matrixInfo.ruby.branches.filter((branch) => branch.status === "primary").map((branch) => branch.version));
  const seen = new Set();
  for (const leg of legs) {
    const key = `${leg.shard}@${leg.ruby_version}`;
    if (seen.has(key)) errors.push(`matrix runs shard ${leg.shard} on Ruby ${leg.ruby_version} more than once`);
    seen.add(key);
    if (!shards.some((shard) => shard.id === leg.shard)) errors.push(`matrix leg names unknown shard ${JSON.stringify(leg.shard)}`);
    if (!ciBranches.includes(leg.ruby_version)) errors.push(`matrix leg runs on Ruby ${leg.ruby_version}, which is not a support-matrix CI branch`);
  }
  for (const shard of shards) {
    const versions = legs.filter((leg) => leg.shard === shard.id).map((leg) => leg.ruby_version);
    if (shard.rubyCoverage === "every-ci-branch") {
      for (const version of ciBranches) {
        if (!versions.includes(version)) errors.push(`shard ${shard.id} must run on every CI Ruby branch but has no Ruby ${version} leg`);
      }
    } else if (shard.rubyCoverage === "one-primary-branch") {
      if (versions.length !== 1) errors.push(`shard ${shard.id} must run on exactly one Ruby branch; found ${versions.length}`);
      // A transitional branch is the next one to leave CI; a shard on it would
      // silently stop running when the branch is retired.
      else if (!primary.has(versions[0])) errors.push(`shard ${shard.id} runs on Ruby ${versions[0]}, which is not a primary branch`);
    }
  }
  return errors;
}

// 1. The checked-in manifest describes `npm test`.
const errors = validateManifest(manifest, packageJson);
assert.deepEqual(errors, [], `${manifestRelativePath} does not match npm test:\n${errors.join("\n")}`);

// Each mutation must be caught, or the validator could pass a drifted manifest.
const firstSensitive = manifest.lanes.find((lane) => lane.sensitivity === "sensitive");
const oneBranchShard = manifest.shards.find((shard) => shard.rubyCoverage === "one-primary-branch");
const withRequires = manifest.lanes.find((lane) => (lane.requires ?? []).length > 0);
assert(firstSensitive && oneBranchShard && withRequires, "fixture assumptions about the manifest no longer hold");

// The plan for several lanes at a time.
const planned = planLanes([
  { script: "a", uses: "app" },
  { script: "b" },
  { script: "c", alone: true },
  { script: "d", uses: "app" },
  { script: "e", requires: ["b"] },
]);
assert.deepEqual(planned.alone.map((lane) => lane.script), ["c"], "a lane with alone runs by itself");
assert.deepEqual(planned.chains.map((chain) => chain.map((lane) => lane.script)), [["a", "d"], ["b", "e"]], "lanes that share something keep their order");
for (const shard of manifest.shards) {
  const lanes = manifest.lanes.filter((lane) => lane.shard === shard.id);
  const plan = planLanes(lanes);
  if (shard.id === "ruby-rails") {
    assert(plan.alone.some((lane) => lane.script === "test:rails-integration"),
      "the todoapp materializer must finish before parallel Bundler and small-app lanes read its Gemfile");
  }
  assert.deepEqual([...plan.alone, ...plan.chains.flat()].map((lane) => lane.script).sort(), lanes.map((lane) => lane.script).sort(), `the plan of ${shard.id} must hold each lane once`);
}
{
  const dropped = clone(manifest);
  dropped.lanes.splice(5, 1);
  expectErrors("dropped lane", dropped, packageJson, /is missing from/);

  const duplicated = clone(manifest);
  duplicated.lanes.push(clone(duplicated.lanes[3]));
  expectErrors("duplicated lane", duplicated, packageJson, /listed more than once/);

  const reordered = clone(manifest);
  [reordered.lanes[3], reordered.lanes[4]] = [reordered.lanes[4], reordered.lanes[3]];
  expectErrors("reordered lane", reordered, packageJson, /order differs from npm test/);

  const extra = clone(manifest);
  extra.lanes.push({ script: "test:agent-smoke", sensitivity: "sensitive", shard: "ruby-compiler", reason: "fixture" });
  expectErrors("lane outside npm test", extra, packageJson, /is not part of npm test/);

  const added = clone(packageJson);
  added.scripts.test += " && npm run test:agent-smoke";
  expectErrors("lane added to npm test only", manifest, added, /test:agent-smoke is missing from/);

  const bareCommand = clone(packageJson);
  bareCommand.scripts.test += " && node scripts/ci/agent-smoke.js";
  expectErrors("bare command in npm test", manifest, bareCommand, /not a plain "npm run <lane>"/);

  const misplaced = clone(manifest);
  misplaced.lanes.find((lane) => lane.script === firstSensitive.script).shard = oneBranchShard.id;
  expectErrors("sensitive lane on one Ruby line", misplaced, packageJson, /Ruby-sensitive lane .* does not run on every CI Ruby branch/);

  const unknownShard = clone(manifest);
  unknownShard.lanes[0].shard = "not-a-shard";
  expectErrors("unknown shard", unknownShard, packageJson, /unknown shard/);

  const unclassified = clone(manifest);
  unclassified.lanes[0].sensitivity = "maybe";
  expectErrors("unknown sensitivity", unclassified, packageJson, /unknown sensitivity/);

  const unexplained = clone(manifest);
  unexplained.lanes[0].reason = " ";
  expectErrors("missing reason", unexplained, packageJson, /lacks a classification reason/);

  const split = clone(manifest);
  const required = split.lanes.find((lane) => lane.script === withRequires.requires[0]);
  required.shard = split.shards.find((shard) => shard.id !== required.shard && shard.rubyCoverage === "every-ci-branch").id;
  expectErrors("required lane in another shard", split, packageJson, /requires .* which runs in shard/);

  const self = clone(manifest);
  self.lanes[0].requires = [self.lanes[0].script];
  expectErrors("self dependency", self, packageJson, /requires itself/);

  const inverted = clone(manifest);
  const dependent = inverted.lanes.find((lane) => lane.script === withRequires.script);
  dependent.alone = true;
  delete inverted.lanes.find((lane) => lane.script === dependent.requires[0]).alone;
  expectErrors("parallel prerequisite of a serial lane", inverted, packageJson, /must also run alone/);

  const emptyShard = clone(manifest);
  emptyShard.shards.push({ id: "empty", rubyCoverage: "every-ci-branch", description: "fixture" });
  expectErrors("shard without lanes", emptyShard, packageJson, /shard empty has no lanes/);
}

// 2. The workflow matrix runs every shard where its coverage says.
const testJob = ci.jobs?.test;
assert(testJob, "ci.yml must define the test job");
assert.equal(testJob.strategy?.["fail-fast"], false, "a failing shard must not cancel the other legs; each leg is separate evidence");
const legs = expandMatrix(testJob.strategy.matrix);
assert.deepEqual(coverageErrors(manifest.shards, legs, supportMatrix), [], `ci.yml test matrix does not cover the shards:\n${coverageErrors(manifest.shards, legs, supportMatrix).join("\n")}`);
assert.deepEqual(
  [...new Set(legs.map((leg) => leg.shard))].sort(),
  manifest.shards.map((shard) => shard.id).sort(),
  "the test matrix must run exactly the manifest's shards",
);
{
  const ciBranches = supportMatrix.ruby.ciBranches;
  const missingBranch = legs.filter((leg) => !(leg.shard === "ruby-rails" && leg.ruby_version === ciBranches.at(-1)));
  assert(coverageErrors(manifest.shards, missingBranch, supportMatrix).some((error) => /has no Ruby .* leg/.test(error)), "a sensitive shard missing one Ruby branch was not reported");
  const transitional = supportMatrix.ruby.branches.find((branch) => branch.status !== "primary")?.version;
  if (transitional) {
    const moved = legs.map((leg) => (leg.shard === oneBranchShard.id ? { ...leg, ruby_version: transitional } : leg));
    assert(coverageErrors(manifest.shards, moved, supportMatrix).some((error) => /not a primary branch/.test(error)), "a one-branch shard on a transitional Ruby was not reported");
  }
  const doubled = [...legs, { ...legs.find((leg) => leg.shard === oneBranchShard.id), ruby_version: ciBranches.at(-1) }];
  assert(coverageErrors(manifest.shards, doubled, supportMatrix).some((error) => /exactly one Ruby branch/.test(error)), "a one-branch shard on two Ruby branches was not reported");
  const unknown = [...legs, { shard: "not-a-shard", ruby_version: ciBranches[0] }];
  assert(coverageErrors(manifest.shards, unknown, supportMatrix).some((error) => /unknown shard/.test(error)), "a leg with an unknown shard was not reported");
}

// The expansion follows GitHub's documented include rules: an entry that only
// adds keys merges into every fitting combination, and an entry that would
// overwrite an original value becomes a new leg.
assert.deepEqual(
  expandMatrix({ os: ["a", "b"], node: [1], include: [{ os: "a", extra: true }, { os: "c", node: 1 }], exclude: [{ os: "b" }] }),
  [{ os: "a", node: 1, extra: true }, { os: "c", node: 1 }],
  "matrix expansion does not follow GitHub's include and exclude rules",
);

// 3. Each leg sets up its own Ruby and runs its shard through the runner.
const testSteps = testJob.steps ?? [];
assert(testSteps.some((step) => step.run === runnerCommand), `the test job must run: ${runnerCommand}`);
assert(!testSteps.some((step) => /\bnpm test\b/.test(step.run ?? "")), "the test job must run shards, not the whole npm test chain on every leg");
assert(testSteps.some((step) => step.with?.["ruby-version"] === "${{ matrix.ruby_version }}"), "each leg must set up the Ruby of its matrix entry");
assert(/\$\{\{ matrix\.shard \}\}/.test(testJob.name) && /\$\{\{ matrix\.ruby_version \}\}/.test(testJob.name), "each leg's check name must show its shard and Ruby line");

// 4. The runner fails fast with the failing lane's exit code and refuses a drifted manifest.
const temporaryRoot = mkdtempSync(join(tmpdir(), "rubyhx-test-shards."));
try {
  const marker = (name) => join(temporaryRoot, `${name}.ran`);
  const touch = (name) => `node -e "require('fs').writeFileSync(process.argv[1], '')" ${JSON.stringify(marker(name))}`;
  const project = {
    name: "test-shards-fixture",
    private: true,
    scripts: {
      test: "npm run test:first && npm run test:failing && npm run test:later && npm run test:other",
      "test:first": touch("first"),
      "test:failing": "node -e \"process.exit(7)\"",
      "test:later": touch("later"),
      "test:other": touch("other"),
    },
  };
  const fixtureManifest = {
    schemaVersion: 1,
    shards: [
      { id: "main", rubyCoverage: "every-ci-branch", description: "fixture" },
      { id: "side", rubyCoverage: "one-primary-branch", description: "fixture" },
    ],
    lanes: [
      { script: "test:first", sensitivity: "sensitive", shard: "main", reason: "fixture" },
      { script: "test:failing", sensitivity: "sensitive", shard: "main", reason: "fixture" },
      { script: "test:later", sensitivity: "sensitive", shard: "main", reason: "fixture" },
      { script: "test:other", sensitivity: "insensitive", shard: "side", reason: "fixture" },
    ],
  };
  const writeProject = (pkg, shardManifest) => {
    writeFileSync(join(temporaryRoot, "package.json"), `${JSON.stringify(pkg, null, 2)}\n`);
    mkdirSync(join(temporaryRoot, "scripts", "ci"), { recursive: true });
    writeFileSync(join(temporaryRoot, manifestRelativePath), `${JSON.stringify(shardManifest, null, 2)}\n`);
  };
  const runShard = (shard, ...more) => spawnSync(process.execPath, [runnerPath, "--root", temporaryRoot, "--shard", shard, ...more], {
    cwd: temporaryRoot,
    encoding: "utf8",
    env: { ...process.env, GITHUB_ACTIONS: "" },
  });

  writeProject(project, fixtureManifest);
  const failing = runShard("main");
  assert.equal(failing.status, 7, `the runner must exit with the failing lane's code; got ${failing.status}\n${failing.stderr}`);
  assert(failing.stderr.includes("FAILED lane test:failing"), "the runner must name the failing lane");
  assert(existsSync(marker("first")) && !existsSync(marker("later")), "the runner must run earlier lanes and stop before later ones");
  assert(!existsSync(marker("other")), "the runner must run only the lanes of the selected shard");
  const report = JSON.parse(readFileSync(join(temporaryRoot, "test", ".generated", "test-shards", "main.json"), "utf8"));
  assert(report.outcome === "fail" && report.failedLane === "test:failing" && report.results.length === 2, "the shard report must record the failing lane");

  // Several lanes at a time: a failure hides no other lane.
  rmSync(marker("first"), { force: true });
  const together = runShard("main", "--jobs", "3");
  assert.equal(together.status, 7, `the parallel runner must exit with the failing lane's code; got ${together.status}\n${together.stderr}`);
  assert(together.stderr.includes("FAILED lane test:failing"), "the parallel runner must name the failing lane");
  assert(existsSync(marker("first")) && existsSync(marker("later")), "the parallel runner must run every lane after a failure");
  const togetherReport = JSON.parse(readFileSync(join(temporaryRoot, "test", ".generated", "test-shards", "main.json"), "utf8"));
  assert(togetherReport.failedLane === "test:failing" && togetherReport.results.length === 3, "the parallel report must hold every lane");

  const passing = runShard("side");
  assert.equal(passing.status, 0, `a passing shard must exit 0\n${passing.stderr}`);
  assert(existsSync(marker("other")), "the runner did not run the selected shard's lane");

  rmSync(marker("first"), { force: true });
  writeProject({ ...project, scripts: { ...project.scripts, test: `${project.scripts.test} && npm run test:first` } }, fixtureManifest);
  const drifted = runShard("main");
  assert.equal(drifted.status, 2, "the runner must refuse a manifest that no longer matches npm test");
  assert(drifted.stderr.includes("more than once"), "the runner must say why the manifest was refused");
  assert(!existsSync(marker("first")), "the runner ran a lane although the manifest was refused");
} finally {
  rmSync(temporaryRoot, { recursive: true, force: true });
}

const counts = manifest.shards.map((shard) => {
  const lanes = manifest.lanes.filter((lane) => lane.shard === shard.id).length;
  const rubies = legs.filter((leg) => leg.shard === shard.id).map((leg) => leg.ruby_version).join("/");
  return `${shard.id}=${lanes} lanes on Ruby ${rubies}`;
});
console.log(`[test-shards] OK: ${manifest.lanes.length} npm test lanes in ${legs.length} CI legs (${counts.join("; ")})`);

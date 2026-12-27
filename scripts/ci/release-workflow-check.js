#!/usr/bin/env node

const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { tmpdir } = require("node:os");
const { join, resolve } = require("node:path");
const yaml = require("js-yaml");

const ciPath = ".github/workflows/ci.yml";
const ci = readFileSync(ciPath, "utf8");
const ciWorkflow = yaml.load(ci);
const repairPath = ".github/workflows/release-repair.yml";
const repair = readFileSync(repairPath, "utf8");
const workflows = `${ci}\n${repair}`;
const packageJson = JSON.parse(readFileSync("package.json", "utf8"));
// Every gate job of ci.yml. A matrix job is one entry: GitHub reports one
// `needs.<id>.result` for it, and that result is `success` only when every leg
// succeeded (hosted run 48387932246 reported `test: failure` when only its Ruby
// 4.0 leg failed). The test job's legs are the shards of scripts/ci/test-shards.json;
// npm run test:test-shards proves the legs cover every npm test lane.
const gateNeeds = [
  "security",
  "haxe-format",
  "node-compatibility",
  "test",
  "rails-browser",
  "rails-runtime",
  "migration-databases",
  "rails-production",
  "release-contracts",
  "differential",
];
// The observer correlates the gate results and gates no lane itself. Release
// still needs it, so publication is the final job of a run whose every job
// succeeded.
const observerJob = "change-impact-observation";
const requiredNeeds = [...gateNeeds, observerJob];

function requireMatch(text, pattern, message) {
  assert.match(text, pattern, message);
}

/**
 * Model GitHub's release-job scheduling contract for focused event-matrix tests. `needs` results
 * are tied to the same workflow run and therefore the same `github.sha`; a missing result is an
 * untested SHA and must be rejected just like failure, cancellation, or skipping.
 */
function canPublish({ eventName, ref, repository, sha, testedSha, needs }) {
  return eventName === "push"
    && ref === "refs/heads/main"
    && repository === "fullofcaffeine/reflaxe.ruby"
    && sha === testedSha
    && requiredNeeds.every((name) => needs[name] === "success");
}

const successfulNeeds = Object.fromEntries(requiredNeeds.map((name) => [name, "success"]));
const base = {
  eventName: "push",
  ref: "refs/heads/main",
  repository: "fullofcaffeine/reflaxe.ruby",
  sha: "a".repeat(40),
  testedSha: "a".repeat(40),
  needs: successfulNeeds,
};
const cases = [
  ["canonical main push after every gate", base, true],
  ["pull request", { ...base, eventName: "pull_request" }, false],
  ["manual arbitrary ref", { ...base, eventName: "workflow_dispatch", ref: "refs/heads/other" }, false],
  ["feature push", { ...base, ref: "refs/heads/feature" }, false],
  ["fork main push", { ...base, repository: "someone/reflaxe.ruby" }, false],
  ["untested SHA", { ...base, testedSha: "b".repeat(40) }, false],
  ["failed gate", { ...base, needs: { ...successfulNeeds, test: "failure" } }, false],
  ["cancelled gate", { ...base, needs: { ...successfulNeeds, "rails-runtime": "cancelled" } }, false],
  ["skipped gate", { ...base, needs: { ...successfulNeeds, security: "skipped" } }, false],
  ["missing gate result", { ...base, needs: { ...successfulNeeds, "release-contracts": undefined } }, false],
  ["missing observation result", { ...base, needs: { ...successfulNeeds, "change-impact-observation": undefined } }, false],
];
for (const [label, context, expected] of cases) {
  assert.equal(canPublish(context), expected, `publication eligibility mismatch: ${label}`);
}

assert(!existsSync(".github/workflows/release.yml"), "separate branch/manual normal release workflow must be removed");
assert(existsSync(repairPath), "existing-tag-only repair workflow must exist");
assert(!existsSync(".github/workflows/security-gitleaks.yml"), "security must be a declared need in the publication graph");
assert(!ci.includes("workflow_dispatch"), "normal CI/publication must not have a manual-ref bypass");
assert(!ci.includes("workflow_run"), "publication must not cross into a separately privileged workflow");
requireMatch(ci, /\n  push:\n\s+branches: \[main\]\n/, "CI must test pushes to main, which publish");
assert(!/push: \{\}/.test(ci), "branch pushes are tested through their pull request, not a second push run");
requireMatch(ci, /pull_request:\n\s+branches: \[main\]/, "CI must test pull requests to main");
requireMatch(ci, /cancel-in-progress: \$\{\{ github\.ref != 'refs\/heads\/main' \}\}/, "main publication runs must not cancel one another");
requireMatch(ci, /\n  security:\n/, "security must be part of the same workflow graph");
requireMatch(ci, /npm audit\n/, "locked dependency audit must gate publication");
requireMatch(ci, /gem install bundler-audit --version 0\.9\.3 --no-document/, "Ruby advisory scanner must be exact");
requireMatch(ci, /npm run security:ruby-advisories/, "Ruby advisory audit must gate publication");
requireMatch(ci, /gitleaks\/gitleaks-action@[0-9a-f]{40}/, "secret scanning action must be commit-pinned");
requireMatch(ci, /actions\/upload-artifact@[0-9a-f]{40}/, "change-impact observation upload must be commit-pinned");
requireMatch(ci, /retention-days: 30/, "change-impact observations must remain available for a bounded review window");

const releaseContractsStart = ci.indexOf("\n  release-contracts:\n");
const observationStart = ci.indexOf("\n  change-impact-observation:\n");
const releaseStart = ci.indexOf("\n  release:\n");
assert.notEqual(releaseContractsStart, -1, "CI must contain the release-contracts job");
assert.notEqual(observationStart, -1, "CI must contain the change-impact observation job");
assert.notEqual(releaseStart, -1, "CI must contain the final release job");
const releaseContracts = ci.slice(releaseContractsStart, observationStart);
const observation = ci.slice(observationStart, releaseStart);
requireMatch(releaseContracts, /ruby-version: "3\.4\.10"/, "public upgrade rehearsal Ruby must be exact");
requireMatch(releaseContracts, /rubygems: "3\.6\.9"/, "public upgrade rehearsal RubyGems must be exact");
requireMatch(releaseContracts, /npm run test:public-upgrade/, "release contracts must exercise the public v0.4.0 upgrade and rollback");
// The needs graph is exact in both directions: a new gate job that the release
// job does not need fails here, and so does a need that is not a job.
const sorted = (values) => [...values].sort();
const gateJobs = Object.keys(ciWorkflow.jobs).filter((id) => id !== "release" && id !== observerJob);
assert.deepEqual(sorted(gateJobs), sorted(gateNeeds), "every CI job except release and the observer must be a release gate, and every release gate a CI job");
assert.deepEqual(sorted(ciWorkflow.jobs.release.needs), sorted(requiredNeeds), "release must need exactly every gate job and the observer");
assert.deepEqual(sorted(ciWorkflow.jobs[observerJob].needs), sorted(gateNeeds), "observer must wait for exactly every gate job");
for (const need of gateNeeds) {
  requireMatch(observation, new RegExp(`\\n      - ${need.replaceAll("-", "\\-")}`), `observer must wait for ${need}`);
}
requireMatch(observation, /if: \$\{\{ always\(\) \}\}/, "observer must record failed and incomplete backstops");
requireMatch(observation, /CI_NEEDS_JSON: \$\{\{ toJSON\(needs\) \}\}/, "observer must receive scheduler-owned job conclusions");
requireMatch(observation, /if-no-files-found: error/, "missing observation artifacts must fail closed");
const release = ci.slice(releaseStart);
requireMatch(
  release,
  /if: >-\n\s+\$\{\{\n\s+!cancelled\(\)/,
  "release must override implicit scheduler status and reject cancellation explicitly",
);
requireMatch(
  release,
  /github\.event_name == 'push'[\s\S]*github\.ref == 'refs\/heads\/main'[\s\S]*github\.repository == 'fullofcaffeine\/reflaxe\.ruby'/,
  "release must be canonical-repository push/main only",
);
for (const need of requiredNeeds) {
  requireMatch(release, new RegExp(`\\n      - ${need.replaceAll("-", "\\-")}`), `release must wait for ${need}`);
  requireMatch(
    release,
    new RegExp(`needs\\.${need.replaceAll("-", "\\-")}\\.result == 'success'`),
    `release must explicitly require successful ${need}`,
  );
}
requireMatch(release, /runs-on: ubuntu-24\.04/, "release runner image must be exact");
requireMatch(release, /permissions:\n\s+contents: write/, "only release content publication needs write authority");
assert(!release.includes("issues: write"), "release must not receive issue write authority");
assert(!release.includes("pull-requests: write"), "release must not receive pull-request write authority");
requireMatch(release, /group: release-\$\{\{ github\.repository \}\}/, "normal and repair publication must share one fixed concurrency group");
requireMatch(release, /cancel-in-progress: false/, "publication must never cancel another publication");
requireMatch(release, /fetch-depth: 0/, "release checkout must include full tag history");
requireMatch(release, /ref: \$\{\{ github\.sha \}\}/, "release must check out the exact CI-tested SHA");
requireMatch(release, /package-manager-cache: false/, "privileged Node setup must disable its implicit npm cache");
assert(!release.includes("actions/cache"), "privileged release must not restore executable caches");
assert(!release.includes("download-artifact"), "privileged release must rebuild instead of importing artifacts");
assert(!release.includes("RELEASE_TOKEN"), "release must use the scoped workflow token, not a broad custom token");

// One lost connection must not fail a job, so every job installs Haxe through the
// script that tries again. The repair workflow builds an old tag, which does not
// have the script, so it keeps the direct commands.
assert(!/\blix (download|use)\b/.test(ci), "ci.yml must install Haxe with scripts/ci/install-haxe.js");
for (const { failures, status } of [{ failures: 2, status: 0 }, { failures: 3, status: 1 }]) {
  const result = installHaxeWithFailures(failures);
  assert.equal(result.status, status, `install-haxe with ${failures} failed downloads: ${result.stdout}${result.stderr}`);
}

for (const { 1: action } of workflows.matchAll(/^\s*uses:\s*([^\s#]+)/gm)) {
  assert.match(action, /@[0-9a-f]{40}$/, `workflow action must use a full commit SHA: ${action}`);
}
assert(!workflows.includes("ubuntu-latest"), "runner images must be explicit");
assert(!/\bnpm install\b/.test(workflows), "workflow dependency installation must use npm ci exclusively");
requireMatch(release, /node-version: "22\.23\.1"/, "release Node must be exact");
requireMatch(release, /test "\$\(npm --version\)" = "10\.9\.8"/, "release npm must be exact");
requireMatch(release, /ruby-version: "3\.4\.10"/, "release Ruby must be exact");
requireMatch(release, /rubygems: "3\.6\.9"/, "release RubyGems must be exact");
requireMatch(release, /node scripts\/ci\/install-haxe\.js "4\.3\.7"/, "release Haxe must be exact");
requireMatch(release, /\.\/node_modules\/\.bin\/semantic-release/, "release must execute the locked semantic-release binary directly");
const transitionIndex = release.indexOf("node scripts/release/prepare-semver-transition.mjs");
const engineIndex = release.indexOf("./node_modules/.bin/semantic-release");
assert(transitionIndex >= 0 && transitionIndex < engineIndex, "release must prepare the historical SemVer bridge before the locked engine");

assert.equal(packageJson.packageManager, "npm@10.9.8", "package manager must pin release npm");
assert.equal(packageJson.scripts?.["test:public-upgrade"], "node scripts/ci/public-release-upgrade-check.js", "public upgrade command must stay executable");
// The engines are floors only. The exact release Node.js and npm are pinned by
// the workflow assertions above and by packageManager, not by an engine ceiling.
assert.equal(packageJson.engines?.node, ">=22.14.0", "package engine must set the tested Node.js floor");
assert.equal(packageJson.engines?.npm, ">=10.9.2", "package engine must set the tested npm floor");
for (const dependency of [
  "@semantic-release/commit-analyzer",
  "@semantic-release/exec",
  "@semantic-release/github",
  "@semantic-release/release-notes-generator",
  "fflate",
  "js-yaml",
  "lix",
  "semantic-release",
  "semver",
]) {
  assert.match(packageJson.devDependencies?.[dependency] ?? "", /^\d+\.\d+\.\d+$/, `${dependency} must be an exact version`);
}
const githubPlugin = packageJson.release.plugins.find((entry) => Array.isArray(entry) && entry[0] === "@semantic-release/github")?.[1];
assert.equal(githubPlugin?.successCommentCondition, false, "release issue/PR success comments must be disabled");
assert.equal(githubPlugin?.failCommentCondition, false, "release failure issues/comments must be disabled");
assert.equal(githubPlugin?.releasedLabels, false, "release issue/PR labeling must be disabled");

requireMatch(repair, /workflow_dispatch:\n\s+inputs:\n\s+tag:/, "repair must accept only an explicit tag input");
requireMatch(repair, /tag:\n\s+description: Existing immutable v<SemVer> tag to verify or resume\n\s+required: true\n\s+type: string/, "repair tag input must be required and typed");
assert(!/^\s+push:/m.test(repair) && !/^\s+pull_request:/m.test(repair), "repair must be manual only");
requireMatch(repair, /permissions:\n\s+contents: write/, "repair needs only release-content write permission");
requireMatch(repair, /group: release-\$\{\{ github\.repository \}\}/, "repair must share the fixed publication concurrency group");
requireMatch(repair, /cancel-in-progress: false/, "repair must never cancel another publication");
requireMatch(repair, /runs-on: ubuntu-24\.04/, "repair runner image must be exact");
const repairValidation = repair.indexOf("Validate that the input tag already exists");
const repairCheckout = repair.indexOf("Checkout only the existing input tag");
assert(repairValidation >= 0 && repairValidation < repairCheckout, "repair must validate tag existence before checkout");
requireMatch(repair, /git\/ref\/tags\/\$\{TAG\}/, "repair must query the existing GitHub tag ref");
requireMatch(repair, /ref: refs\/tags\/\$\{\{ inputs\.tag \}\}/, "repair must check out only the input tag");
requireMatch(repair, /persist-credentials: false/, "repair checkout must not retain Git tag push credentials");
requireMatch(repair, /fetch-depth: 0/, "repair must fetch full tag history");
requireMatch(repair, /REPAIR_TOOL_SHA: \$\{\{ github\.workflow_sha \}\}/, "repair tooling must bind to the reviewed workflow commit");
assert(!/ref:\s+main\b/.test(repair), "repair must never check out main");
assert(!repair.includes("semantic-release"), "repair must never derive a release version");
assert(!/^\s*git tag(?:\s|$)/m.test(repair), "repair must never create, move, or delete a tag");
requireMatch(repair, /node-version: "22\.23\.1"/, "repair Node must be exact");
requireMatch(repair, /ruby-version: "3\.4\.10"/, "repair Ruby must be exact");
requireMatch(repair, /rubygems: "3\.6\.9"/, "repair RubyGems must be exact");
requireMatch(repair, /lix download haxe "4\.3\.7"/, "repair Haxe must be exact");
requireMatch(repair, /release-hosting\.mjs repair/, "repair must use the shared hosted identity state machine");
const repairBuild = repair.indexOf("prepare-release-artifacts.js");
const repairToolOverlay = repair.indexOf('git archive "$REPAIR_TOOL_SHA" scripts/release');
const repairReconcile = repair.indexOf("release-hosting.mjs repair");
assert(repairBuild >= 0 && repairBuild < repairToolOverlay, "tag artifacts must be built before repair tooling is overlaid");
assert(repairToolOverlay < repairReconcile, "reviewed repair tooling must be installed before reconciliation");

console.log(`[release-workflow] OK: ${cases.length} publication event and gate cases`);

/** Runs scripts/ci/install-haxe.js with a `lix` whose first `failures` calls fail as a lost connection does. */
function installHaxeWithFailures(failures) {
  const root = mkdtempSync(join(tmpdir(), "install-haxe-"));
  try {
    const bin = join(root, "node_modules/.bin");
    mkdirSync(bin, { recursive: true });
    const calls = join(root, "calls");
    writeFileSync(join(bin, "lix"), `#!/bin/sh\necho call >> "${calls}"\n[ "$(wc -l < "${calls}")" -gt ${failures} ] || exit 244\n`, { mode: 0o755 });
    writeFileSync(join(bin, "haxe"), "#!/bin/sh\necho 4.3.7\n", { mode: 0o755 });
    const githubPath = join(root, "github-path");
    const result = spawnSync(process.execPath, [resolve("scripts/ci/install-haxe.js"), "4.3.7"], {
      cwd: root,
      encoding: "utf8",
      env: { ...process.env, GITHUB_PATH: githubPath },
    });
    assert.equal(existsSync(githubPath), result.status === 0, "install-haxe adds the binaries to the job only after a complete install");
    return result;
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

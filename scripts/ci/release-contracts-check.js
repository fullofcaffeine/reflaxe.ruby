#!/usr/bin/env node

/**
 * Release contracts gate. `npm run ci:release-contracts` runs it after the
 * support-matrix check and before the workflow, hosting, artifact, and
 * consumer-install checks.
 *
 * This file checks machine sources first and prose last:
 *
 *  1. Package identity: package.json, haxelib.json, haxe_libraries/*.hxml.
 *  2. The semantic-release configuration in package.json.
 *  3. npm dependency pins and the fail-closed npm publisher link.
 *  4. Ruby dependency evidence: the support matrix against the reference
 *     Gemfile.lock, runtime fixture Gemfile lines, and security floors.
 *  5. The Ruby stdlib coverage manifest.
 *  6. CI and Dependabot configuration, parsed as YAML.
 *  7. npm script wiring in package.json.
 *  8. Source contracts: strings that release builders, package checks,
 *     generators, and tasks must keep. Each entry names what it protects.
 *  9. Docs that restate a machine fact, checked against that fact.
 * 10. A short table of safety-critical prose pins (PROSE_PINS).
 * 11. Repository prose style.
 *
 * Other checks own these facts. Do not pin them here again:
 *
 *  - Ruby, Node.js, Haxe, Rails, and Prism versions in CI, package metadata,
 *    the gemspec, and the support docs: scripts/ci/support-matrix-check.js.
 *  - The publication graph and the release and repair job shape:
 *    scripts/ci/release-workflow-check.js.
 *  - The `0.0.0` development sentinel: scripts/ci/version-sync-check.js.
 *  - The disabled npm publisher hooks, executed:
 *    scripts/ci/semantic-release-npm-disabled-check.mjs.
 *
 * Do not pin doc wording. A doc pin breaks the release gate whenever someone
 * rewords or moves the doc. Add an entry to PROSE_PINS only when the missing
 * statement would mislead a consumer about release or security behaviour, and
 * give the reason. A fact that a machine source owns belongs in sections 1-9.
 */

const { spawnSync } = require("node:child_process");
const { existsSync, readFileSync, readdirSync } = require("node:fs");
const yaml = require("js-yaml");
const { brokenLinks, trackedMarkdown } = require("./lib/docs-links");

function fail(message) {
  console.error(`[release-contracts] ERROR: ${message}`);
  process.exitCode = 1;
}

const textCache = new Map();
function read(path) {
  if (!textCache.has(path)) textCache.set(path, readFileSync(path, "utf8"));
  return textCache.get(path);
}

function readJson(path) {
  return JSON.parse(read(path));
}

function readYaml(path) {
  return yaml.load(read(path));
}

function expectIncludes(haystack, needle, label) {
  if (!haystack.includes(needle)) {
    fail(`${label} missing ${needle}`);
  }
}

function expectExcludes(haystack, needle, label) {
  if (haystack.includes(needle)) {
    fail(`${label} must not include ${needle}`);
  }
}

// An exact npm version such as 1.2.3 or 1.2.3-rc.1. Ranges (^, ~, >=, x, *) do not match.
const EXACT_VERSION = /^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/;

// Compare dotted numeric versions (2.10.2, 8.1.4.1). A "-suffix" is ignored.
// Returns a negative number, zero, or a positive number.
function compareVersions(left, right) {
  const a = left.split("-")[0].split(".").map(Number);
  const b = right.split("-")[0].split(".").map(Number);
  for (let index = 0; index < Math.max(a.length, b.length); index += 1) {
    const difference = (a[index] ?? 0) - (b[index] ?? 0);
    if (difference !== 0) return difference;
  }
  return 0;
}

// The versions a Gemfile.lock resolves for one gem. Platform suffixes such as
// "-x86_64-linux-gnu" are removed, so "2.10.2-arm64-darwin" gives "2.10.2".
function lockedGemVersions(lock, gem) {
  return [...lock.matchAll(new RegExp(`^    ${gem} \\(([^)]+)\\)$`, "gm"))].map((match) => match[1].split("-")[0]);
}

function markdownFilesUnder(directory) {
  return readdirSync(directory, { withFileTypes: true })
    .flatMap((entry) => {
      const path = `${directory}/${entry.name}`;
      if (entry.isDirectory()) return markdownFilesUnder(path);
      return entry.isFile() && entry.name.endsWith(".md") ? [path] : [];
    })
    .sort();
}

function escapeRegExp(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

const packageJson = readJson("package.json");
const packageLock = readJson("package-lock.json");
const haxelibJson = readJson("haxelib.json");
const haxerc = readJson(".haxerc");
const supportMatrix = readJson("lib/hxruby/support_matrix.json");

// ---------------------------------------------------------------------------
// 1. Package identity and class paths.
// ---------------------------------------------------------------------------

if (packageJson.name !== "reflaxe-ruby") {
  fail(`package.json name must be reflaxe-ruby, got ${packageJson.name}`);
}
if (haxelibJson.name !== "reflaxe.ruby") {
  fail(`haxelib.json name must be reflaxe.ruby, got ${haxelibJson.name}`);
}
if (haxelibJson.classPath !== "src") {
  fail(`haxelib.json classPath must be src, got ${haxelibJson.classPath}`);
}
if ((haxelibJson.reflaxe?.stdPaths ?? []).join("\n") !== "std\nstd/ruby/_std") {
  fail('haxelib.json reflaxe.stdPaths must be ["std", "std/ruby/_std"]');
}
{
  const rubyHxml = read("haxe_libraries/reflaxe.ruby.hxml");
  const clientHxml = read("haxe_libraries/railshx.client.hxml");
  if (!rubyHxml.includes("-cp ${SCOPE_DIR}/std/")) {
    fail("haxe_libraries/reflaxe.ruby.hxml must include std/ classpath");
  }
  if (!rubyHxml.includes("-cp ${SCOPE_DIR}/std/ruby/_std/")) {
    fail("haxe_libraries/reflaxe.ruby.hxml must include source-layout _std overrides");
  }
  if (!clientHxml.includes("-cp ${SCOPE_DIR}/std/")) {
    fail("haxe_libraries/railshx.client.hxml must include std/ classpath");
  }
  if (!clientHxml.includes("--macro rails.macros.HotwireContractMacro.enable()")) {
    fail("haxe_libraries/railshx.client.hxml must enable shared @:hotwireContract expansion");
  }
  for (const forbidden of ["std/ruby/_std", "CompilerBootstrap", "CompilerInit", "-lib reflaxe"]) {
    if (clientHxml.includes(forbidden)) {
      fail(`haxe_libraries/railshx.client.hxml must not include Ruby target wiring: ${forbidden}`);
    }
  }
}

// ---------------------------------------------------------------------------
// 2. semantic-release configuration (package.json "release").
// ---------------------------------------------------------------------------

const releaseConfig = packageJson.release;
if (!releaseConfig || !Array.isArray(releaseConfig.plugins)) {
  fail("package.json release.plugins must be configured");
} else {
  for (const plugin of [
    "./scripts/release/analyze-commits.mjs",
    "@semantic-release/exec",
    "@semantic-release/github",
  ]) {
    if (!releaseConfig.plugins.some((entry) => Array.isArray(entry) ? entry[0] === plugin : entry === plugin)) {
      fail(`semantic-release plugin missing: ${plugin}`);
    }
  }

  if ((releaseConfig.branches ?? []).join("\n") !== "main") {
    fail("semantic-release must use normal releases from main only");
  }
  if (releaseConfig.tagFormat !== "v${version}") {
    fail("semantic-release tagFormat must be canonical v${version}");
  }
  const policyPlugin = releaseConfig.plugins.find(
    (entry) => Array.isArray(entry) && entry[0] === "./scripts/release/analyze-commits.mjs"
  );
  if (!policyPlugin || JSON.stringify(policyPlugin[1]?.approvedStableMajors) !== "[1]") {
    fail("release policy must record the reviewed approval of stable major 1 only");
  }
  if (policyPlugin?.[1]?.historicalPrereleaseBaseline !== "v0.1.0-beta.2" || policyPlugin?.[1]?.transitionAliasTag !== "v0.0.0") {
    fail("release policy must pin the public beta baseline and reserved local-only transition alias");
  }

  const execPlugin = releaseConfig.plugins.find((entry) => Array.isArray(entry) && entry[0] === "@semantic-release/exec");
  const prepareCmd = execPlugin?.[1]?.prepareCmd ?? "";
  expectIncludes(prepareCmd, "prepare-release-artifacts.js ${nextRelease.version} ${nextRelease.gitTag} ${nextRelease.gitHead}", "@semantic-release/exec prepareCmd");
  expectIncludes(execPlugin?.[1]?.publishCmd ?? "", "release-hosting.mjs finalize ${nextRelease.version} ${nextRelease.gitTag} ${nextRelease.gitHead}", "@semantic-release/exec publishCmd");
  if (releaseConfig.plugins.some((entry) => ["@semantic-release/git", "@semantic-release/changelog"].includes(Array.isArray(entry) ? entry[0] : entry))) {
    fail("release configuration must not create release commits or mutate CHANGELOG.md");
  }
  if (releaseConfig.plugins.some((entry) => (Array.isArray(entry) ? entry[0] : entry) === "@semantic-release/npm")) {
    fail("release configuration must not enable npm registry publication");
  }

  const githubPlugin = releaseConfig.plugins.find((entry) => Array.isArray(entry) && entry[0] === "@semantic-release/github");
  if (releaseConfig.plugins.indexOf(githubPlugin) > releaseConfig.plugins.indexOf(execPlugin)) {
    fail("GitHub must upload the draft before the exec plugin verifies and publishes it");
  }
  if (githubPlugin?.[1]?.draftRelease !== true) {
    fail("GitHub releases must remain draft until hosted bytes pass verification");
  }
  const githubAssets = githubPlugin?.[1]?.assets ?? [];
  expectIncludes(githubPlugin?.[1]?.releaseBodyTemplate ?? "", "## v${nextRelease.version}", "GitHub release body heading");
  expectIncludes(githubPlugin?.[1]?.releaseBodyTemplate ?? "", "${nextRelease.notes}", "GitHub generated release notes");
  if (!githubAssets.some((asset) => asset?.path === "dist/reflaxe.ruby-release.zip" && asset?.name === "reflaxe.ruby-${nextRelease.version}.zip")) {
    fail("@semantic-release/github assets must include the Haxelib package zip");
  }
  if (!githubAssets.some((asset) => asset?.path === "dist/hxruby-release.gem" && asset?.name === "hxruby-${nextRelease.version}.gem")) {
    fail("@semantic-release/github assets must include the hxruby gem");
  }
  if (!githubAssets.some((asset) => asset?.path === "dist/reflaxe.ruby-release.zip.sha256.json" && asset?.name === "reflaxe.ruby-${nextRelease.version}.zip.sha256.json")) {
    fail("@semantic-release/github assets must include exact Haxelib SHA-256 metadata");
  }
  if (!githubAssets.some((asset) => asset?.path === "dist/hxruby-release.gem.sha256.json" && asset?.name === "hxruby-${nextRelease.version}.gem.sha256.json")) {
    fail("@semantic-release/github assets must include exact gem SHA-256 metadata");
  }
  if (!githubAssets.some((asset) => asset?.label?.includes("${nextRelease.version}"))) {
    fail("@semantic-release/github asset label must include the release version");
  }
  if (githubPlugin?.[1]?.successCommentCondition !== false || githubPlugin?.[1]?.failCommentCondition !== false || githubPlugin?.[1]?.releasedLabels !== false) {
    fail("@semantic-release/github must not require issue or pull-request write permissions");
  }
}

// ---------------------------------------------------------------------------
// 3. npm dependency pins (package.json, package-lock.json).
// ---------------------------------------------------------------------------

// Exact-pin policy (AGENTS.md): every devDependency is an exact version, and
// package-lock.json resolves that same version. This checks the shape, not the
// numbers, so a consistent Dependabot bump passes and only drift fails.
const lockRootDevDependencies = packageLock.packages?.[""]?.devDependencies ?? {};
for (const [name, version] of Object.entries(packageJson.devDependencies ?? {})) {
  if (lockRootDevDependencies[name] !== version) {
    fail(`package-lock.json must list devDependency ${name} as ${version}; found ${lockRootDevDependencies[name]}`);
  }
  if (version.startsWith("file:")) continue;
  if (!EXACT_VERSION.test(version)) {
    fail(`devDependency ${name} must be an exact version, not ${version}`);
  }
  const lockedVersion = packageLock.packages?.[`node_modules/${name}`]?.version;
  if (lockedVersion !== version) {
    fail(`devDependency ${name} is ${version} in package.json but ${lockedVersion} in package-lock.json`);
  }
}
// The release policy (semver), release automation (semantic-release), the Haxe
// toolchain manager (lix), manifest parsing (js-yaml), and the deterministic ZIP
// writer (fflate) must stay direct devDependencies, so the loop above pins them.
for (const name of ["semver", "semantic-release", "lix", "js-yaml", "fflate"]) {
  if (packageJson.devDependencies?.[name] == null) {
    fail(`${name} must stay a direct, exactly pinned devDependency`);
  }
}
// Security floor: js-yaml 5.5.0 fixes GHSA-2883-xcg3-v3hh.
if (compareVersions(packageJson.devDependencies?.["js-yaml"] ?? "0", "5.5.0") < 0) {
  fail("release manifest parsing must use the patched js-yaml 5.5.0 or later");
}
// semantic-release-npm-disabled-check.mjs executes the replacement's hooks.
// These checks make sure npm installs that replacement and nothing else.
const disabledNpmPluginPackage = readJson("scripts/release/semantic-release-npm-disabled/package.json");
if (packageJson.devDependencies?.["@semantic-release/npm"] !== "file:scripts/release/semantic-release-npm-disabled") {
  fail("the unused npm registry publisher must resolve to the checked-in fail-closed replacement");
}
if (
  disabledNpmPluginPackage.name !== "@semantic-release/npm"
  || !EXACT_VERSION.test(disabledNpmPluginPackage.version ?? "")
  || disabledNpmPluginPackage.private !== true
) {
  fail("the disabled npm publisher package must be a private @semantic-release/npm with an exact version");
}
// semantic-release depends on @semantic-release/npm. npm reuses the checked-in
// replacement only when its version satisfies that range; otherwise npm adds the
// real publisher under semantic-release. So the lockfile must hold exactly one
// @semantic-release/npm, and it must be the link to the replacement.
const npmPublisherPaths = Object.keys(packageLock.packages ?? {}).filter((path) => path.endsWith("node_modules/@semantic-release/npm"));
const linkedNpmPublisher = packageLock.packages?.["node_modules/@semantic-release/npm"];
if (
  npmPublisherPaths.length !== 1
  || linkedNpmPublisher?.link !== true
  || linkedNpmPublisher?.resolved !== "scripts/release/semantic-release-npm-disabled"
) {
  fail(
    "package-lock.json must resolve every @semantic-release/npm to scripts/release/semantic-release-npm-disabled; " +
      `found ${npmPublisherPaths.join(", ") || "none"}. Raise the replacement version to satisfy semantic-release's range`
  );
}
if (packageLock.packages?.["scripts/release/semantic-release-npm-disabled"]?.version !== disabledNpmPluginPackage.version) {
  fail("package-lock.json must record the disabled npm publisher at its package.json version");
}

// ---------------------------------------------------------------------------
// 4. Ruby dependency evidence (support matrix, reference Gemfile and lock,
//    runtime fixture materializers).
// ---------------------------------------------------------------------------

// The committed reference app. Dependabot updates its Gemfile.lock, so Rails and
// SQLite evidence is read from it instead of from literals in this file.
const todoappGemfile = read("examples/todoapp_rails/build/rails/Gemfile");
const todoappLock = read("examples/todoapp_rails/build/rails/Gemfile.lock");
// The verified Rails version comes from the support matrix, and the support matrix
// must agree with the reference Gemfile.lock. A Rails bump in the lock therefore
// fails here until the matrix and the docs that state the version agree with it.
const { railsLine, railsVersion } = supportMatrix.railsHx.verifiedRuntime;
const [railsFixtureRange] = supportMatrix.railsHx.fixtureDependencyRequirements ?? [];
{
  const lockedRails = lockedGemVersions(todoappLock, "rails").join(", ");
  if (lockedRails !== railsVersion) {
    fail(
      `support_matrix.json railsVersion is ${railsVersion}, but the todoapp Gemfile.lock has rails ${lockedRails || "missing"}; ` +
        "update the support matrix and the Rails docs to the locked version"
    );
  }
  if (!railsVersion.startsWith(`${railsLine}.`)) {
    fail(`support_matrix.json railsVersion ${railsVersion} is not on railsLine ${railsLine}`);
  }
}
// Materializers that write a Rails Gemfile must copy the fixture range or the
// exact verified Rails version from the support matrix.
const railsRangeFixtures = [
  "examples/todoapp_rails/build/rails/Gemfile",
  "scripts/rails/todoapp.js",
  "scripts/ci/rails-interop-smoke.js",
  "scripts/ci/action-controller-params-smoke.js",
  "scripts/ci/lib/rails-host-app.js",
];
const railsExactFixtures = [
  "scripts/ci/active-storage-smoke.js",
  "scripts/ci/active-job-smoke.js",
  "scripts/ci/action-cable-smoke.js",
  "scripts/ci/action-mailer-smoke.js",
];
for (const path of railsRangeFixtures) {
  expectIncludes(read(path), `gem "rails", "${railsFixtureRange}"`, `${path} Rails fixture range from support_matrix.json`);
}
for (const path of railsExactFixtures) {
  expectIncludes(read(path), `gem "rails", "${railsVersion}"`, `${path} exact Rails runtime evidence`);
}
// Security floors are minimums, not exact pins: an in-range update passes. The
// committed Gemfile states the requirement with a floor at or above the patched
// version, every materializer must copy it, and the lock must meet that floor.
for (const [gem, patchedFloor, fixtures] of [
  ["sqlite3", "2.10.2", [
    "examples/todoapp_rails/build/rails/Gemfile",
    "scripts/rails/todoapp.js",
    "scripts/ci/rails-interop-smoke.js",
    "scripts/ci/active-storage-smoke.js",
    "scripts/ci/lib/rails-host-app.js",
  ]],
  ["json", "2.21.2", ["examples/todoapp_rails/build/rails/Gemfile", "scripts/rails/todoapp.js"]],
]) {
  const requirement = todoappGemfile.match(new RegExp(`^gem "${gem}".*$`, "m"))?.[0];
  const declaredFloor = requirement?.match(/">=\s*(\d+(?:\.\d+)*)"/)?.[1];
  if (declaredFloor == null || compareVersions(declaredFloor, patchedFloor) < 0) {
    fail(`todoapp committed Gemfile must require ${gem} ">= ${patchedFloor}" or higher; found ${requirement ?? "no gem line"}`);
    continue;
  }
  for (const path of fixtures) {
    expectIncludes(read(path), requirement, `${path} ${gem} requirement`);
  }
  const locked = lockedGemVersions(todoappLock, gem);
  if (locked.length === 0 || locked.some((version) => compareVersions(version, declaredFloor) < 0)) {
    fail(`todoapp Gemfile.lock must resolve ${gem} ${declaredFloor} or later; found ${locked.join(", ") || "none"}`);
  }
}

// ---------------------------------------------------------------------------
// 5. Ruby stdlib coverage manifest (lib/hxruby/stdlib_coverage.json).
// ---------------------------------------------------------------------------

{
  const rubyStdlibCoverage = readJson("lib/hxruby/stdlib_coverage.json");
  if (rubyStdlibCoverage.schemaVersion !== 1) {
    fail("Ruby stdlib coverage schema version must remain explicit");
  }
  if (rubyStdlibCoverage.supportMatrix !== "lib/hxruby/support_matrix.json") {
    fail("Ruby stdlib coverage must consume the canonical support matrix");
  }
  if (rubyStdlibCoverage.scope?.completeness !== "curated-not-whole-stdlib") {
    fail("Ruby stdlib coverage must retain its bounded completeness claim");
  }
  if (
    rubyStdlibCoverage.rbsGeneration?.scope !== "strict-precise-or-omitted-subset" ||
    rubyStdlibCoverage.rbsGeneration?.evidence !== "npm run test:rbs-generator" ||
    rubyStdlibCoverage.rbsGeneration?.claim !== "generator-infrastructure-not-library-coverage"
  ) {
    fail("Ruby stdlib coverage must retain its bounded deterministic RBS generation contract");
  }
  if (JSON.stringify(rubyStdlibCoverage.rubyBranches) !== JSON.stringify(supportMatrix.ruby.ciBranches)) {
    fail("Ruby stdlib coverage branches must match canonical Ruby CI branches");
  }
  const domain = (id) => rubyStdlibCoverage.domains?.find((entry) => entry.id === id);
  const uriCoverage = domain("library.uri");
  if (
    uriCoverage?.coverageStatus !== "implemented-public" ||
    JSON.stringify(uriCoverage.facadePaths) !== JSON.stringify(["std/ruby/URI.hx", "std/ruby/URIValue.hx"]) ||
    !uriCoverage.evidence?.includes("npm run test:uri-facade") ||
    uriCoverage.contractProvenance?.kind !== "reviewed-rbs"
  ) {
    fail("Ruby stdlib coverage must retain the bounded reviewed-RBS URI contract");
  }
  const open3Coverage = domain("library.open3");
  if (
    open3Coverage?.coverageStatus !== "implemented-public" ||
    JSON.stringify(open3Coverage.facadePaths) !==
      JSON.stringify([
        "std/ruby/Open3.hx",
        "std/ruby/Open3Capture.hx",
        "std/ruby/Open3Executable.hx",
        "std/ruby/Open3Status.hx",
      ]) ||
    !open3Coverage.evidence?.includes("npm run test:open3-facade") ||
    open3Coverage.contractProvenance?.kind !== "reviewed-rbs-plus-official-gem-source"
  ) {
    fail("Ruby stdlib coverage must retain the bounded reviewed Open3 capture contract");
  }
  const setCoverage = domain("library.set");
  if (
    setCoverage?.coverageStatus !== "implemented-public" ||
    JSON.stringify(setCoverage.facadePaths) !== JSON.stringify(["std/ruby/Set.hx"]) ||
    !setCoverage.evidence?.includes("npm run test:set-facade") ||
    setCoverage.contractProvenance?.kind !== "reviewed-rbs-plus-supported-ruby-sources" ||
    setCoverage.contractProvenance?.release !== "v4.0.3" ||
    setCoverage.contractProvenance?.library !== "core/set" ||
    JSON.stringify(setCoverage.contractProvenance?.implementationSources?.map(({ repository, release }) => ({
      repository,
      release,
    }))) !== JSON.stringify([
      { repository: "https://github.com/ruby/set", release: "v1.1.0" },
      { repository: "https://github.com/ruby/set", release: "v1.1.1" },
      { repository: "https://github.com/ruby/ruby", release: "v4.0.0" },
    ])
  ) {
    fail("Ruby stdlib coverage must retain the bounded reviewed Set contract");
  }
  const timeCoverage = domain("core.time");
  if (
    timeCoverage?.coverageStatus !== "implemented-public" ||
    JSON.stringify(timeCoverage.facadePaths) !== JSON.stringify(["std/ruby/Time.hx"]) ||
    !timeCoverage.evidence?.includes("npm run test:time-date-facade") ||
    timeCoverage.runtimeProbe?.require !== undefined ||
    timeCoverage.contractProvenance?.kind !== "reviewed-rbs-plus-supported-ruby-sources" ||
    timeCoverage.contractProvenance?.release !== "v4.0.3" ||
    timeCoverage.contractProvenance?.library !== "core/time"
  ) {
    fail("Ruby stdlib coverage must retain the bounded reviewed core Time contract");
  }
  const dateCoverage = domain("library.date");
  if (
    dateCoverage?.coverageStatus !== "implemented-public" ||
    JSON.stringify(dateCoverage.facadePaths) !== JSON.stringify(["std/ruby/Date.hx"]) ||
    !dateCoverage.evidence?.includes("npm run test:time-date-facade") ||
    dateCoverage.runtimeProbe?.require !== "date" ||
    dateCoverage.runtimeProbe?.gem !== "date" ||
    dateCoverage.contractProvenance?.kind !== "reviewed-rbs-plus-supported-ruby-sources" ||
    dateCoverage.contractProvenance?.release !== "v4.0.3" ||
    dateCoverage.contractProvenance?.library !== "stdlib/date/0"
  ) {
    fail("Ruby stdlib coverage must retain the bounded reviewed Date contract");
  }
}

// ---------------------------------------------------------------------------
// 6. CI and Dependabot configuration, parsed as YAML.
// ---------------------------------------------------------------------------

const workflowFiles = readdirSync(".github/workflows").filter((name) => /\.ya?ml$/.test(name)).sort();
const workflows = Object.fromEntries(workflowFiles.map((file) => [file, readYaml(`.github/workflows/${file}`)]));
const ci = workflows["ci.yml"] ?? {};
const repairWorkflow = workflows["release-repair.yml"] ?? {};

function stepsOf(job) {
  return Array.isArray(job?.steps) ? job.steps : [];
}

if (ci.env?.HAXE_VERSION !== haxerc.version) {
  fail(`ci.yml env.HAXE_VERSION must equal the .haxerc Haxe version ${haxerc.version}; found ${ci.env?.HAXE_VERSION}`);
}

// The jobs that the release job depends on, the display name GitHub reports for
// each (status checks match on that name), and the commands each must run.
// release-workflow-check.js owns the needs graph and the release job itself.
const CI_JOBS = [
  // Each leg runs one shard of the npm test lanes; test-shards-check.js owns the shard coverage.
  {
    id: "test",
    commands: ['node scripts/ci/install-haxe.js "${{ env.HAXE_VERSION }}"', 'node scripts/ci/run-test-shard.js --shard "${{ matrix.shard }}"'],
    rubyFromMatrix: true,
    minimumTimeout: 30,
  },
  { id: "node-compatibility", commands: ["npm run ci:version-sync"] },
  {
    id: "release-contracts",
    name: "Release contracts",
    commands: ["node scripts/ci/version-sync-check.js", "npm run test:release-version-policy", "npm run ci:release-contracts"],
  },
  {
    id: "rails-browser",
    name: "RailsHx browser sentinel",
    commands: ["./node_modules/.bin/playwright install-deps chromium", "./node_modules/.bin/playwright install chromium", "npm run test:todoapp-playwright"],
  },
  {
    id: "rails-runtime",
    name: "RailsHx runtime integration / Ruby ${{ matrix.ruby_version }}",
    commands: ["npm run test:rails-runtime"],
    rubyFromMatrix: true,
  },
  {
    id: "rails-production",
    name: "RailsHx production dogfood",
    commands: ["npm run test:todoapp-production", "npm run benchmark:stable -- --require-rails"],
  },
  { id: "release", name: "Release exact CI-tested commit", commands: [] },
];
for (const { id, name, commands, rubyFromMatrix, minimumTimeout } of CI_JOBS) {
  const job = ci.jobs?.[id];
  if (job == null) {
    fail(`ci.yml must define the ${id} job`);
    continue;
  }
  if (name != null && job.name !== name) {
    fail(`ci.yml job ${id} must keep the status-check name "${name}"; found "${job.name}"`);
  }
  const runs = stepsOf(job).map((step) => step.run ?? "").join("\n");
  for (const command of commands) {
    expectIncludes(runs, command, `ci.yml job ${id} steps`);
  }
  if (rubyFromMatrix && !stepsOf(job).some((step) => step.with?.["ruby-version"] === "${{ matrix.ruby_version }}")) {
    fail(`ci.yml job ${id} must set up Ruby from its ruby_version matrix`);
  }
  if (minimumTimeout != null && !(job["timeout-minutes"] >= minimumTimeout)) {
    fail(`ci.yml job ${id} needs timeout-minutes of at least ${minimumTimeout}; found ${job["timeout-minutes"]}`);
  }
}
for (const [file, workflow] of [["ci.yml", ci], ["release-repair.yml", repairWorkflow]]) {
  const actions = Object.values(workflow.jobs ?? {}).flatMap((job) => stepsOf(job).map((step) => step.uses ?? ""));
  for (const action of ["actions/checkout", "actions/setup-node", "ruby/setup-ruby"]) {
    if (!actions.some((uses) => uses.startsWith(`${action}@`))) {
      fail(`${file} must use ${action}`);
    }
  }
}
expectExcludes(read(".github/workflows/ci.yml"), "FORCE_JAVASCRIPT_ACTIONS_TO_NODE24", "CI workflow");
// Exact-pin policy for Actions: every `uses:` in every workflow is a full commit
// SHA, and one action has one SHA in all workflows. Dependabot bumps every copy at
// once, so a consistent bump passes; a tag, a branch, or a partial bump fails.
{
  const actionShas = new Map();
  for (const file of workflowFiles) {
    for (const job of Object.values(workflows[file]?.jobs ?? {})) {
      for (const reference of [job.uses, ...stepsOf(job).map((step) => step.uses)].filter(Boolean)) {
        const [, action, sha] = reference.match(/^([^@]+)@([0-9a-f]{40})$/) ?? [];
        if (sha == null) {
          fail(`${file} must pin ${reference} to a full 40-character commit SHA`);
          continue;
        }
        const first = actionShas.get(action);
        if (first == null) {
          actionShas.set(action, { file, sha });
        } else if (first.sha !== sha) {
          fail(`${action} must use one SHA in every workflow: ${first.file} has ${first.sha}, ${file} has ${sha}`);
        }
      }
    }
  }
}
// Dependabot proposes updates for every locked ecosystem, including the reference
// Rails app, and waits 14 days before it proposes a new version (haxe_ruby-99t1.14).
{
  const updates = readYaml(".github/dependabot.yml")?.updates ?? [];
  for (const [ecosystem, directory] of [
    ["github-actions", "/"],
    ["npm", "/"],
    ["bundler", "/examples/todoapp_rails/build/rails"],
  ]) {
    if (!updates.some((update) => update["package-ecosystem"] === ecosystem && update.directory === directory)) {
      fail(`.github/dependabot.yml must update ${ecosystem} in ${directory}`);
    }
  }
  for (const update of updates) {
    if (update.cooldown?.["default-days"] !== 14) {
      fail(
        `.github/dependabot.yml ${update["package-ecosystem"]} in ${update.directory} must set cooldown.default-days to 14; ` +
          `found ${update.cooldown?.["default-days"]}`
      );
    }
  }
}

// ---------------------------------------------------------------------------
// 7. npm script wiring (package.json "scripts").
// ---------------------------------------------------------------------------

function npmRunTargets(command) {
  return new Set([...(command ?? "").matchAll(/npm run ([\w:.-]+)/g)].map((match) => match[1]));
}

// `npm test` is the full local and CI suite. These gates must stay in it.
{
  const fullSuite = npmRunTargets(packageJson.scripts?.test);
  for (const gate of [
    "test:full-stack-shared-behavior",
    "test:ruby-stdlib-coverage",
    "test:ruby-ast-inventory",
    "test:rbs-generator",
    "test:uri-facade",
    "test:csv-facade",
    "test:open3-facade",
    "test:set-facade",
    "test:time-date-facade",
    "test:examples-compile",
    "test:devisehx-core",
    "test:devisehx-controller",
    "test:haxelib-package",
    "test:gem-package",
    "test:reflaxe-lazy-function-field",
    "test:yard-adopt-generator",
    "test:generator-common",
    "test:haxe-libraries",
    "test:diagnostic-hints",
    "test:diagnostics",
    "test:diagnostic-codes",
    "test:docs-diagnostics",
    "test:check-json-diagnostics",
  ]) {
    if (!fullSuite.has(gate)) fail(`package.json scripts.test must run npm run ${gate}`);
  }
}
// The CI release-contracts job runs `ci:release-contracts`; these checks must stay in it.
{
  const releaseContracts = npmRunTargets(packageJson.scripts?.["ci:release-contracts"]);
  for (const gate of ["test:release-workflow", "test:release-hosting", "test:release-artifacts", "test:release-consumer-install"]) {
    if (!releaseContracts.has(gate)) fail(`package.json scripts.ci:release-contracts must run npm run ${gate}`);
  }
}
// The todoapp commits its generated Rails output, with its copy of the runtime.
{
  const copy = "examples/todoapp_rails/build/rails/app/lib/railshx/runtime/hxruby/core.rb";
  if (read(copy) !== read("runtime/hxruby/core.rb")) {
    fail(`${copy} is not the current runtime/hxruby/core.rb: run \`npm run todoapp:compile\` and commit the result`);
  }
}
// A moved document or a renamed heading must not leave a dead link behind.
for (const problem of brokenLinks(".", trackedMarkdown("."))) fail(problem);
// `test:rails-runtime` is the CI Rails runtime lane. Each part must require a
// real Rails boot rather than skip when Rails is missing. The install generator
// proves zeitwerk:check in an existing Rails app only with a real Rails boot.
{
  const requiredRailsLanes = new Set(
    [...(packageJson.scripts?.["test:rails-runtime"] ?? "").matchAll(/REQUIRE_RAILS=1 npm run ([\w:.-]+)/g)].map((match) => match[1])
  );
  for (const lane of [
    "test:plain-rails-claims",
    "test:rails-component-runtime",
    "test:active-record-result-runtime",
    "test:rails-model-contracts",
    "test:action-controller-params",
    "test:action-mailer",
    "test:active-job",
    "test:active-storage",
    "test:turbo-streams",
    "test:action-cable",
    "test:rails-integration",
    "test:migration-adoption-parity",
    "test:rails-interop",
    "test:rails-app-generator",
    "test:scaffold-cli",
  ]) {
    if (!requiredRailsLanes.has(lane)) fail(`package.json scripts.test:rails-runtime must run REQUIRE_RAILS=1 npm run ${lane}`);
  }
  // The job runs the same list with several lanes at a time. The script refuses a list that it cannot read.
  const order = spawnSync(process.execPath, ["scripts/ci/run-rails-runtime.js", "--dry-run"], { encoding: "utf8" });
  if (order.status !== 0) fail(order.stderr.trim());
  const ordered = order.stdout.split(/\n|, then /).filter((lane) => lane !== "");
  if (ordered.length !== requiredRailsLanes.size || !ordered.every((lane) => requiredRailsLanes.has(lane))) {
    fail("scripts/ci/run-rails-runtime.js must run each lane of package.json scripts.test:rails-runtime once");
  }
}
// Each named script must keep invoking the file that implements it.
for (const [script, fragment] of [
  ["test:ruby-ast-inventory", "ruby-ast-inventory-check.js"],
  ["test:rbs-generator", "rbs_generator_test.rb"],
  ["test:rbs-generator", "rbs-generator-smoke.js"],
  ["test:examples-compile", "examples-compile-smoke.js"],
  ["test:devisehx-core", "devisehx-core-smoke.js"],
  ["test:devisehx-controller", "devisehx-controller-smoke.js"],
  ["test:reflaxe-lazy-function-field", "reflaxe-lazy-function-field-check.js"],
  ["test:yard-adopt-generator", "yard-adopt-generator-smoke.js"],
  ["test:generator-common", "test/generators/common_test.rb"],
  ["test:development-watcher", "development_watcher_test.rb"],
  ["test:todoapp-playwright", "todoapp-playwright.js"],
  ["test:todoapp-production", "production-smoke"],
  ["test:haxelib-package", "haxelib-package-check.js"],
  ["test:gem-package", "gem-package-check.js"],
  ["test:release-artifacts", "release-artifact-reproducibility-check.js"],
  ["test:release-workflow", "release-workflow-check.js"],
  ["test:release-hosting", "release-hosting-check.mjs"],
  ["test:release-consumer-install", "release-consumer-install-smoke.js"],
  ["release:haxelib-package", "build-haxelib-package.js"],
  ["release:gem-package", "build-gem-package.js"],
  ["benchmark:stable", "stable-viability.js"],
]) {
  expectIncludes(packageJson.scripts?.[script] ?? "", fragment, `package.json scripts.${script}`);
}

// ---------------------------------------------------------------------------
// 8. Source contracts. Each entry is [path, required strings, forbidden
//    strings]; each string is paired with what it protects. These pin code,
//    not prose: builders and package checks must keep listing the files the
//    release artifacts ship, and safety guards must keep their tests.
// ---------------------------------------------------------------------------

const SOURCE_CONTRACTS = [
  // Release version policy and the historical SemVer bridge.
  ["scripts/release/analyze-commits.mjs", [
    ['from "@semantic-release/commit-analyzer"', "official Conventional Commit analyzer"],
    ['from "@semantic-release/release-notes-generator"', "official release note generator"],
    ['from "semver"', "SemVer parsing"],
    ["validateTagLineage", "tag lineage validation"],
    ["approvedStableMajors", "stable major approval"],
  ], [
    ['readFileSync("package.json"', "tracked package metadata must not seed version lineage"],
  ]],
  ["scripts/release/prepare-semver-transition.mjs", [
    ["git push --tags", "transition safety explanation"],
    ["newest merged prerelease", "transition baseline guard"],
  ]],
  ["scripts/ci/release-version-policy-check.mjs", [
    ['from "semantic-release"', "runs the real release engine"],
    ['"99.99.99"', "package-independence fixture"],
  ]],
  ["scripts/ci/version-sync-check.js", [
    ["DEVELOPMENT_VERSION", "version sentinel check"],
    ["release version policy must document the development sentinel", "sentinel documentation check"],
    ["railshx.client", "client library sentinel check"],
  ]],
  // Deterministic artifacts built from the tested Git tree.
  ["scripts/release/deterministic-zip.js", [
    ['require("fflate")', "deterministic ZIP writer"],
    ["FIXED_MTIME", "fixed ZIP timestamps"],
    ["validateEntryNames", "ZIP structural validation"],
  ]],
  ["scripts/release/artifact-utils.js", [
    ["artifact-manifest.json", "full content manifest"],
    ["sha256", "SHA-256 identity"],
  ]],
  ["scripts/release/prepare-release-artifacts.js", [
    ['"hxruby-release.gem.sha256.json"', "fixed gem sidecar output"],
    ['"reflaxe.ruby-release.zip.sha256.json"', "fixed ZIP sidecar output"],
    ['release-hosting.mjs", "local"', "pre-tag local identity gate"],
  ]],
  ["scripts/release/build-haxelib-package.js", [
    ["createDeterministicZip", "deterministic ZIP builder"],
    ["extractGitSource", "tested-commit input"],
    ['"--run", "Run", "build", "_Build"', "Reflaxe package build"],
    ['"vendor", "reflaxe"', "vendored Reflaxe"],
    ['"lib/"', "Ruby support library"],
    ['"vendor/genes/src/"', "vendored Genes"],
    ['"hxruby.gemspec"', "gemspec for lix consumers"],
    ['"std/ruby/Open3.hx"', "Open3 facade"],
    ['"std/ruby/Open3Capture.hx"', "Open3 capture facade"],
    ['"std/ruby/Open3Executable.hx"', "Open3 executable facade"],
    ['"std/ruby/Open3Status.hx"', "Open3 status facade"],
    ['"std/ruby/Set.hx"', "Set facade"],
    ['"std/ruby/Time.hx"', "Time facade"],
    ['"std/ruby/TimeParsing.hx"', "Time parsing facade"],
    ['"std/ruby/Date.hx"', "Date facade"],
    ['"std/rails/active_support/RailsTime.hx"', "Rails Time facade"],
    ['"std/rails/active_support/TimeZone.hx"', "Rails TimeZone facade"],
    ['"std/rails/active_support/TimeWithZone.hx"', "Rails TimeWithZone facade"],
    ['"docs/temporal-apis.md"', "temporal guide"],
  ], [
    ['spawnSync("zip"', "the host zip tool is not deterministic"],
    ['"haxe_libraries/"', "repository-local lix files must not ship"],
  ]],
  ["scripts/release/build-gem-package.js", [
    ["extractGitSource", "tested-commit input"],
    ['"print RbConfig.ruby"', "selected Ruby binding"],
    ['"Gem::GemRunner.new.run(ARGV)"', "selected RubyGems runner"],
  ], [
    ['run("gem"', "ambient gem executable"],
  ]],
  ["scripts/ci/release-artifact-reproducibility-check.js", [
    ["DIRTY_WORKTREE_MARKER", "dirty checkout exclusion"],
    ["UNTRACKED_WORKTREE_MARKER", "untracked checkout exclusion"],
    ["Pacific/Honolulu", "environment variation"],
    ["unsafe executable mode", "mode rejection"],
    ["cwd-sensitive ruby resolver escaped repository context", "cwd-sensitive Ruby regression fixture"],
    ["ambient gem executable must not build release artifacts", "ambient gem executable regression fixture"],
  ]],
  // Hosted release identity.
  ["scripts/release/release-hosting.mjs", [
    ["published-immutable", "hosted release finalizer"],
    ["unexpected assets", "fail-closed asset set"],
    ['"ls-remote"', "local and origin tag identity"],
    ["releases?per_page=100", "authenticated draft release lookup"],
  ]],
  ["scripts/ci/release-hosting-check.mjs", [
    ["completed immutable release must be verification-only", "hosted release state tests"],
    ["draft lookup must use one tag request", "draft lookup regression test"],
  ]],
  ["scripts/ci/public-release-upgrade-check.js", [
    ["releases/download/${baseline.tag}", "public release asset path"],
    ["3de7a3133bc2c7032eceb64d03f52de9bdc9b50401690a9ab5912772faf189c3", "v0.4.0 Haxelib identity"],
    ["3b775ca2f869404e067c861b5f989204ca8aef59f233d6a5448c8a08d3725a65", "v0.4.0 gem identity"],
  ]],
  // Packaged-file inventories: what the package checks prove each artifact ships.
  ["scripts/ci/haxelib-package-check.js", [
    ["src/Std.cross.hx", "generated std overrides"],
    ["lib/hxruby/stdlib_coverage.json", "stdlib catalog"],
    ["lib/hxruby/rbs/source_parser.rb", "RBS parser"],
    ["lib/hxruby/rbs/haxe_extern_renderer.rb", "RBS renderer"],
    ["packaged RBS generator mismatch", "packaged RBS generator smoke"],
    ["src/ruby/URI.hx", "URI facade"],
    ["src/ruby/URIValue.hx", "URI value facade"],
    ["src/ruby/CSV.hx", "CSV facade"],
    ["src/ruby/CSVGenerateOptions.hx", "CSV generation options"],
    ["src/ruby/CSVParseOptions.hx", "CSV parse options"],
    ["src/ruby/CSVRow.hx", "CSV row"],
    ["CsvPackageContract.hx", "packaged CSV runtime check"],
    ["src/ruby/Open3.hx", "Open3 facade"],
    ["src/ruby/Open3Capture.hx", "Open3 capture facade"],
    ["src/ruby/Open3Executable.hx", "Open3 executable facade"],
    ["src/ruby/Open3Status.hx", "Open3 status facade"],
    ["Open3PackageContract.hx", "packaged Open3 runtime check"],
    ["src/ruby/Set.hx", "Set facade"],
    ["SetPackageContract.hx", "packaged Set runtime check"],
    ["src/ruby/Time.hx", "Time facade"],
    ["src/ruby/TimeParsing.hx", "Time parsing facade"],
    ["src/ruby/Date.hx", "Date facade"],
    ["TimeDatePackageContract.hx", "packaged Time/Date runtime check"],
    ["src/rails/active_support/RailsTime.hx", "Rails Time facade"],
    ["src/rails/active_support/TimeZone.hx", "Rails TimeZone facade"],
    ["src/rails/active_support/TimeWithZone.hx", "Rails TimeWithZone facade"],
    ["RailsTimePackageContract.hx", "packaged Rails temporal compile check"],
    ["src/devisehx/Auth.hx", "DeviseHx companion"],
    ["src/devisehx/macros/ContractTools.hx", "DeviseHx companion"],
    ["src/devisehx/macros/DeviseModelMacro.hx", "DeviseHx companion"],
    ["src/devisehx/macros/RubyFragments.hx", "DeviseHx companion"],
    ["src/devisehx/routes/DeviseRoutes.hx", "DeviseHx companion"],
    ["src/devisehx/test/IntegrationHelpers.hx", "DeviseHx companion"],
    ["vendor/reflaxe/PATCHES.md", "vendored Reflaxe provenance"],
    ["vendor/reflaxe/src/reflaxe/helpers/ClassFieldHelper.hx", "patched Reflaxe helper"],
    ["packaged haxelib.json must be sanitized", "sanitized haxelib.json"],
    ['"haxe_libraries/"', "repository-local lix files excluded"],
    ['haxelib", ["newrepo"]', "isolated Haxelib repository"],
    ['"-lib"', "installed -lib consumer"],
    ["installed haxelib CLI mismatch", "installed Haxelib CLI"],
    ["TODO: lower", "unlowered output guard"],
    ["verifyArtifactManifest", "exact content check"],
    ["sidecar.sha256", "exact byte check"],
  ]],
  ["scripts/ci/gem-package-check.js", [
    ["installed gem missing tasks", "installed task registration"],
    ["rubyDefaultGemPath", "isolated gem path"],
    ["std/rails/turbo/Turbo.hx", "Turbo facade"],
    ["std/ruby/TimeParsing.hx", "Time parsing facade"],
    ["std/rails/active_support/RailsTime.hx", "Rails Time facade"],
    ["std/rails/active_support/TimeZone.hx", "Rails TimeZone facade"],
    ["std/rails/active_support/TimeWithZone.hx", "Rails TimeWithZone facade"],
    ["lib/hxruby/stdlib_coverage.json", "stdlib catalog"],
    ["lib/hxruby/rbs/source_parser.rb", "RBS parser"],
    ["lib/hxruby/rbs/haxe_extern_renderer.rb", "RBS renderer"],
    ["scripts/rbs/generate-extern.rb", "RBS command"],
    ["packaged gem RBS generator mismatch", "packaged RBS command smoke"],
    ["std/ruby/URI.hx", "URI facade"],
    ["std/ruby/URIValue.hx", "URI value facade"],
    ["std/ruby/CSV.hx", "CSV facade"],
    ["std/ruby/CSVGenerateOptions.hx", "CSV generation options"],
    ["std/ruby/CSVParseOptions.hx", "CSV parse options"],
    ["std/ruby/CSVRow.hx", "CSV row"],
    ["std/ruby/Open3.hx", "Open3 facade"],
    ["std/ruby/Open3Capture.hx", "Open3 capture facade"],
    ["std/ruby/Open3Executable.hx", "Open3 executable facade"],
    ["std/ruby/Open3Status.hx", "Open3 status facade"],
    ["std/ruby/Set.hx", "Set facade"],
    ["std/ruby/Time.hx", "Time facade"],
    ["std/ruby/Date.hx", "Date facade"],
    ["railshx.client gem smoke", "client library smoke"],
    ["vendor/genes/src/genes/Generator.hx", "vendored Genes"],
    ["hxruby:production", "production task"],
    ["verifyArtifactManifest", "exact content check"],
    ["sidecar.sha256", "exact byte check"],
  ]],
  // The gem's own file list. support-matrix-check.js owns the Ruby floor and
  // the rule that the gemspec declares no runtime dependencies.
  ["hxruby.gemspec", [
    ['spec.name = "hxruby"', "gem name"],
    ["std/**/*.hx", "Haxe std sources"],
    ["lib/hxruby/stdlib_coverage.json", "stdlib catalog"],
    ["scripts/rbs/*.rb", "RBS command"],
    ["vendor/genes/src/**/*.hx", "vendored Genes"],
  ], [
    ["devise", "DeviseHx stays a companion, not a gem dependency"],
  ]],
  // Vendored Reflaxe patch and its regression test.
  ["scripts/ci/reflaxe-lazy-function-field-check.js", [
    ["test/reflaxe_lazy_function_field/compile.hxml", "lazy function-field runtime regression"],
    ["lazySwitchCount !== 2", "dual call-site contract"],
  ]],
  ["vendor/reflaxe/src/reflaxe/helpers/ClassFieldHelper.hx", [
    ["case TLazy(resolve): resolveLazyType(resolve());", "vendored lazy type resolver"],
  ]],
  // Security, shared-behaviour, and stdlib catalog checks.
  ["scripts/ci/ruby-advisory-check.js", [
    ['const expectedVersion = "bundler-audit 0.9.3"', "exact Ruby advisory scanner"],
    ['"*Gemfile.lock"', "advisory lock inventory"],
    ["test/fixtures/security/vulnerable.lock", "advisory detection fixture"],
  ]],
  ["scripts/ci/full-stack-shared-behavior-smoke.js", [
    ["Ruby and JavaScript outputs are not byte-identical", "two-target byte parity guard"],
  ]],
  ["scripts/ci/ruby-stdlib-coverage-check.js", [
    ["support_matrix.json", "catalog support-matrix lock"],
    ["committed ruby facade is missing", "complete facade accounting"],
  ]],
  // Migration parser. support-matrix-check.js owns the exact Prism version and
  // its activation; these keep the user-facing Gemfile line and hint.
  ["lib/hxruby/generators/migration_parser_profile.rb", [
    ['PRISM_GEMFILE_LINE = %(gem "prism", "#{PRISM_VERSION}", group: :development)', "Gemfile line"],
  ]],
  ["lib/hxruby/generators/migration_parser.rb", [
    ["MigrationParserProfile::PRISM_INSTALL_HINT", "actionable diagnostic"],
  ]],
  // Strict RBS and YARD adoption.
  ["lib/hxruby/generators/adopt.rb", [
    ["--devise-hhx-views", "DeviseHx view adoption"],
    ["--yard PATH", "YARD adoption"],
    ["class YardSourceParser", "YARD adoption"],
    ["no broad fallback type is synthesized", "no broad fallback types"],
    ["HXRuby::Rbs::SourceParser", "shared strict RBS parser"],
    ["HXRuby::Rbs::HaxeExternRenderer", "shared strict RBS renderer"],
    ["--rbs must resolve to a file inside", "strict RBS path boundary"],
    ["checked_gem_ruby_files", "automatic gem YARD adoption"],
    ["yard_signature_tags", "automatic gem YARD adoption"],
    ["merge_gem_service_contracts", "automatic gem YARD adoption"],
    ['.railshx", "gems", "devise"', "DeviseHx inventory path"],
    ["render_devise_doc", "DeviseHx inventory doc"],
  ]],
  ["lib/generators/hxruby/adopt/adopt_generator.rb", [
    ["class_option :yard", "Rails adopt generator YARD option"],
    ['["--yard", hxruby_option(:yard)]', "Rails adopt generator YARD forwarding"],
  ]],
  ["lib/hxruby/rbs/source_parser.rb", [
    ["class SourceParser", "packaged strict RBS parser"],
    ["strict: false", "RBS adoption compatibility mode"],
  ]],
  ["lib/hxruby/rbs/haxe_extern_renderer.rb", [
    ["canonical: true", "canonical RBS extern renderer"],
    ["Inferred from strict deterministic RBS metadata", "strict RBS output marker"],
  ]],
  ["lib/hxruby/rbs/extern_generator.rb", [
    ["File.realpath", "RBS canonical path boundary"],
  ]],
  ["scripts/ci/rbs-generator-smoke.js", [
    ["byte-identical canonical output", "RBS deterministic smoke"],
    ["must resolve to a file inside", "RBS symlink-escape smoke"],
  ]],
  ["scripts/ci/yard-adopt-generator-smoke.js", [
    ["Unable to parse YARD source", "YARD malformed-source smoke"],
    ["generated YARD contract widened into forbidden escape hatch", "YARD escape-hatch smoke"],
    ['run("haxe"', "YARD contract compiles"],
  ]],
  ["scripts/ci/rails-adopt-generator-smoke.js", [
    ["strict gem YARD contract contains forbidden broad escape", "automatic gem YARD adoption smoke"],
    ["strict RBS contract contains forbidden broad escape", "strict RBS adoption smoke"],
    ["RBS symlink escape", "strict RBS path smoke"],
    ["Unterminated RBS declaration", "strict RBS malformed-file smoke"],
    ["Ruby source escapes the resolved gem lib root", "automatic gem YARD path smoke"],
    ["strict YARD contract: DemoAuth::SessionManager", "automatic gem YARD discovery smoke"],
  ]],
  // RailsHx tasks, watcher, and app generator.
  ["lib/hxruby/tasks.rb", [
    ['require "hxruby/support_matrix"', "support diagnostics"],
    ["HXRuby::SupportMatrix.ruby_error", "Ruby support diagnostics"],
    ["HXRuby::SupportMatrix.ruby_warning", "Ruby support warnings"],
    ["HXRuby::SupportMatrix.node_error", "Node support diagnostics"],
    ["HXRuby::SupportMatrix.node_warning", "Node support warnings"],
    ["HXRuby::SupportMatrix.haxe_error", "Haxe support diagnostics"],
    ["HXRuby::SupportMatrix.rails_warning", "Rails support warnings"],
    ['require "rake"', "Rake tasks"],
    ['["--yard", ENV["YARD"]]', "YARD adoption task option"],
    ["task :start", "start task"],
    ["task :dev", "dev task"],
    ["start_with_watch", "start with watcher"],
    ["HXRUBY_WATCH_SKIP_INITIAL=1", "single-build dev runner"],
    ["hxruby:watch:all", "coordinated watcher"],
    ["task :routes", "routes task"],
    ["task :doctor", "doctor task"],
    ["task :check", "check task"],
    ["syntax_check_generated_ruby", "generated Ruby syntax check"],
    ["validate_generated_artifacts_for_check", "generated artifact validation"],
    ["task :clean", "clean task"],
    ["clean_owned_outputs", "manifest-owned cleanup"],
    ["task :production", "production task"],
    ["assets:precompile", "production asset build"],
    ["HXRuby::HaxeLibraries.arguments", "plain Haxe library resolution"],
    ["HXRuby::HaxeLibraries.missing_library_help", "missing library message"],
  ], [
    ["def watch_task", "change-aware watcher replaced per-task watchers"],
  ]],
  ["lib/hxruby/development_watcher.rb", [
    ["discover_build_inputs", "watcher input discovery"],
    ["waiting for the edit burst to settle", "watcher debounce"],
    ["rebuild failed", "recoverable watcher failures"],
  ]],
  ["lib/hxruby/generators/app.rb", [
    ["bin/railshx-prod", "production runner"],
    ["render_railshx_client_hxml", "client library file"],
    // haxe_ruby-99t1.17: the release files must build both targets with lix and with plain Haxe.
    ['scaffold.call("haxe_libraries/reflaxe.ruby.hxml", render_reflaxe_ruby_hxml)', "lix resolver file"],
    ["-cp ${SCOPE_DIR}/.haxelib/reflaxe,ruby/", "lix resolver path"],
    ["The optional `--rbs` and `--yard` commands are service-specific", "generated app RBS guidance"],
    ["-lib railshx.client", "client library"],
    ["HomeController", "starter controller"],
    ["HomeIndexView", "starter view"],
    ["@:railsRoutes", "Haxe-owned routes"],
    ["hxruby:dev", "development runner"],
    ["hxruby:start:watch", "start with watcher"],
    ["hxruby:production", "production task"],
  ]],
  ["scripts/rails/todoapp.js", [
    ["assets:precompile", "production smoke asset build"],
    ["zeitwerk:check", "production smoke autoload check"],
    ["todoapp_rails_release.tgz", "production smoke release archive"],
    ["HXRUBY_WATCH_DEBOUNCE_MS", "debounced watcher"],
    ['command === "watch"', "recoverable watcher compile failure"],
  ]],
  ["Rakefile", [
    ["namespace :todoapp", "todoapp tasks"],
    ["task :start", "todoapp start task"],
    ["task :dev", "todoapp development task"],
    ['"HXRUBY_WATCH_SKIP_INITIAL=1"', "todoapp single-build development runner"],
    ["start_todoapp_with_watch", "todoapp watcher"],
    ["task :production", "todoapp production task"],
    ["namespace :rails", "Rails generator tasks"],
    ["task :routes", "routes generator task"],
    ["task :controller", "controller generator task"],
    ["namespace :package", "package tasks"],
  ]],
  ["scripts/benchmark/stable-viability.js", [
    ["npm_config_user_agent", "invoking npm benchmark identity"],
  ]],
];
for (const [path, required, forbidden = []] of SOURCE_CONTRACTS) {
  const source = read(path);
  for (const [needle, protects] of required) {
    expectIncludes(source, needle, `${path} (${protects})`);
  }
  for (const [needle, protects] of forbidden) {
    expectExcludes(source, needle, `${path} (${protects})`);
  }
}

// ---------------------------------------------------------------------------
// 9. Docs that restate a machine fact. These compare the doc against the
//    machine owner, so a reworded or moved paragraph passes and only a wrong
//    fact fails.
// ---------------------------------------------------------------------------

// The verified Rails version that a doc states must be the locked one.
for (const path of ["README.md", "prd.md", "docs/getting-started.md", "docs/compatibility-matrix.md", "docs/railshx-production-readiness.md"]) {
  for (const [, stated] of read(path).matchAll(/Rails `(\d+(?:\.\d+){2,3})`/g)) {
    if (stated !== railsVersion) {
      fail(`${path} states Rails ${stated}, but the verified locked Rails is ${railsVersion}`);
    }
  }
}

const reviewRecordPrefix = "docs/reviews/";
const currentDocs = ["README.md", "prd.md", "SECURITY.md", "SUPPORT.md", ...markdownFilesUnder("docs")].filter(
  (path) => !path.startsWith(reviewRecordPrefix)
);

// The Prism version that a doc tells applications to add must be the version
// the migration parser enforces (support_matrix.json migrationParser.version).
for (const path of currentDocs) {
  for (const match of read(path).matchAll(/gem "prism", "(\d+\.\d+\.\d+)"|Prism `(\d+\.\d+\.\d+)`/g)) {
    const stated = match[1] ?? match[2];
    if (stated !== supportMatrix.migrationParser.version) {
      fail(`${path} states Prism ${stated}, but the migration parser requires ${supportMatrix.migrationParser.version}`);
    }
  }
}

// Every current guide has a link in the index, or a reader cannot find it.
const docsIndex = read("docs/README.md");
for (const path of currentDocs.filter((doc) => /^docs\/(?!README|AGENTS)[^/]+\.md$/.test(doc))) {
  expectIncludes(docsIndex, `](${path.slice("docs/".length)})`, "docs/README.md index");
}

// A workflow file that a current doc names must exist, so security and release
// docs cannot point at a removed workflow.
for (const path of ["AGENTS.md", ...currentDocs]) {
  for (const [workflowPath] of read(path).matchAll(/\.github\/workflows\/[A-Za-z0-9_.-]+\.ya?ml/g)) {
    if (!existsSync(workflowPath)) {
      fail(`${path} names ${workflowPath}, which does not exist`);
    }
  }
}

// docs/release-live-evidence.md is the hosted release audit record (AGENTS.md
// release rules). Check its shape, not its wording. A section with a tested
// source SHA records that SHA as a full commit. A section that also links a
// published release tag records the SHA-256 of both consumer artifacts for one
// of the versions it links, and the host immutability state. The record also
// keeps a no-release continuity proof.
{
  const evidencePath = "docs/release-live-evidence.md";
  const evidence = read(evidencePath);
  const recordsDigests = (section, version) =>
    [`hxruby-${version}.gem`, `reflaxe.ruby-${version}.zip`].every((asset) =>
      new RegExp(`\`${escapeRegExp(asset)}\`[^\\n]*\`[0-9a-f]{64}\``).test(section)
    );
  let recordedPublications = 0;
  for (const section of evidence.split(/^## /m).slice(1)) {
    if (!section.includes("| Tested source SHA |")) continue;
    const title = section.slice(0, section.indexOf("\n"));
    if (!/\| Tested source SHA \| `[0-9a-f]{40}` \|/.test(section)) {
      fail(`${evidencePath} "${title}" must record the tested source SHA as a 40-character commit`);
    }
    const versions = [...new Set([...section.matchAll(/\/releases\/tag\/v(\d+\.\d+\.\d+)\)/g)].map((match) => match[1]))];
    if (versions.length === 0) continue; // A no-release record has no artifacts.
    recordedPublications += 1;
    if (!versions.some((version) => recordsDigests(section, version))) {
      fail(
        `${evidencePath} "${title}" must record the SHA-256 of both hxruby-<version>.gem and ` +
          `reflaxe.ruby-<version>.zip for ${versions.join(" or ")}`
      );
    }
    if (!/immutable=true|native immutable flag \| `false`/.test(section)) {
      fail(`${evidencePath} "${title}" must record whether GitHub keeps the release immutable`);
    }
  }
  if (recordedPublications === 0) {
    fail(`${evidencePath} must record at least one hosted publication`);
  }
  if (!/^## .*no-release continuity/im.test(evidence)) {
    fail(`${evidencePath} must keep a no-release continuity proof`);
  }
}

// ---------------------------------------------------------------------------
// 10. Safety-critical prose pins. Each statement is one a consumer relies on
//     to get, verify, or trust a release, or to report a vulnerability, and
//     that no machine source states for them. Matching ignores line wrapping.
//     Keep this table short and give each entry a reason.
// ---------------------------------------------------------------------------

const PROSE_PINS = [
  // Where genuine artifacts come from, and where they do not.
  {
    path: "docs/release-artifacts.md",
    mustContain: "GitHub Releases is currently the sole public distribution host",
    why: "consumers must know the only genuine source of the ZIP, the gem, and their sidecars",
  },
  {
    path: "docs/packages-and-installation.md",
    mustContain: "GitHub Releases is currently the sole public distribution host",
    why: "the install guide is where consumers look for the artifact source",
  },
  {
    path: "docs/release-artifacts.md",
    mustContain: "does not publish it to the Haxelib registry",
    why: "a registry package with the same name is not ours",
  },
  {
    path: "docs/release-artifacts.md",
    mustContain: "does not push it to RubyGems.org",
    why: "a RubyGems.org gem with the same name is not ours",
  },
  {
    paths: currentDocs,
    mustNotMatch: /\bgem install hxruby\b/,
    why: "an install by gem name fetches from RubyGems.org, which does not host hxruby",
  },
  {
    paths: currentDocs,
    mustNotMatch: /\bhaxelib install reflaxe\.ruby\b/,
    why: "an install by library name fetches from the Haxelib registry, which does not host reflaxe.ruby",
  },
  // How to verify what was downloaded.
  {
    path: "docs/release-artifacts.md",
    mustContain: "Digest::SHA256.file",
    why: "the consumer verification steps must compute the artifact digest and compare it with the sidecar",
  },
  {
    path: "docs/packages-and-installation.md",
    mustContain: "release-artifacts.md",
    why: "the install guide must send consumers to the sidecar verification steps before they install",
  },
  // What installing the gem pulls in.
  {
    path: "docs/release-artifacts.md",
    mustContain: "The gem has no runtime dependencies",
    why: "consumers decide on a local install from this; support-matrix-check.js enforces it in the gemspec",
  },
  {
    path: "docs/packages-and-installation.md",
    mustContain: "The gem has no runtime dependencies",
    why: "same disclosure in the install guide",
  },
  // Who can publish, and how to report a vulnerability.
  {
    path: "SECURITY.md",
    mustContain: "https://github.com/fullofcaffeine/reflaxe.ruby/security/advisories/new",
    why: "the private vulnerability reporting channel",
  },
  {
    path: "SUPPORT.md",
    mustContain: "repository-scoped `GITHUB_TOKEN`",
    why: "release authority: publication uses only the workflow token, not a personal or broad token",
  },
  {
    path: "SUPPORT.md",
    mustContain: "There is no secondary privileged maintainer today",
    why: "adopters must know that security response and release depend on one maintainer",
  },
  // Release history and provenance a reviewer relies on.
  {
    path: "docs/release-live-evidence.md",
    mustContain: "`v0.0.0` alias is absent",
    why: "the remote proof that the local-only SemVer transition alias was never published",
  },
  {
    path: "vendor/reflaxe/PATCHES.md",
    mustContain: "024937acffd242f129265d969a840d3779f02bcd",
    why: "upstream provenance of the patched Reflaxe code that the ZIP ships",
  },
  // Maturity.
  {
    path: "README.md",
    mustNotContain: "pre-1.0",
    why: "support_matrix.json records stable 1.x; the landing page must not contradict it",
  },
];

function normalizeSpace(text) {
  return text.replace(/\s+/g, " ");
}

for (const pin of PROSE_PINS) {
  for (const path of pin.paths ?? [pin.path]) {
    const text = normalizeSpace(read(path));
    if (pin.mustContain != null && !text.includes(normalizeSpace(pin.mustContain))) {
      fail(`${path} must state "${pin.mustContain}": ${pin.why}`);
    }
    if (pin.mustNotContain != null && text.includes(normalizeSpace(pin.mustNotContain))) {
      fail(`${path} must not state "${pin.mustNotContain}": ${pin.why}`);
    }
    if (pin.mustNotMatch != null && pin.mustNotMatch.test(text)) {
      fail(`${path} must not contain ${pin.mustNotMatch}: ${pin.why}`);
    }
  }
}

// The compiler copies each runtime file into applications, so each one names its own licence.
for (const name of readdirSync("runtime/hxruby").filter((file) => file.endsWith(".rb"))) {
  if (!read(`runtime/hxruby/${name}`).includes("# SPDX-License-Identifier: MIT\n")) {
    fail(`runtime/hxruby/${name} must start with the MIT notice of the other runtime files (LICENSE-OUTPUT.md)`);
  }
}

// ---------------------------------------------------------------------------
// 11. Repository prose style. Public prose uses compact punctuation; this keeps
//     the README and the guides from drifting back to em dashes. It checks a
//     character, not wording.
// ---------------------------------------------------------------------------

{
  const emDash = String.fromCodePoint(0x2014);
  for (const path of ["README.md", "prd.md", ...markdownFilesUnder("docs")]) {
    expectExcludes(read(path), emDash, `${path} prose style`);
  }
}

if (process.exitCode) {
  process.exit(process.exitCode);
}

console.log("[release-contracts] OK");

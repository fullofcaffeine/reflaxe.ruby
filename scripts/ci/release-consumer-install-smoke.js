#!/usr/bin/env node

// Consumer install from the two release files (haxe_ruby-99t1.17).
//
// Why this script exists: the package checks prove each file alone. An app
// author uses both together: the gem gives the install generator and the Rake
// tasks, and the ZIP gives the compiler. A trial with release v1.27.0 found
// that the pair could not build both targets: with plain Haxe the client
// build stopped at `-lib railshx.client`, and with lix the server build
// stopped at `-lib reflaxe.ruby`.
//
// What it proves, for each Haxe toolchain:
// - a Rails-shaped app that installs the gem and the ZIP, and runs the
//   install generator, builds the server target and the client target through
//   the Rake tasks;
// - before the ZIP is installed, the failed build names the missing library
//   and the command that installs it.
//
// The two toolchains:
// - plain: the Haxe compiler and the Haxelib client, with no lix shim. `-lib`
//   goes to Haxelib.
// - lix: the lix `haxe` shim. The generated `.haxerc` makes it read
//   `haxe_libraries/*.hxml` only.
// CI installs Haxe through lix, so the plain lane starts the compiler and the
// Haxelib client that lix downloaded, without the shim. A lane that cannot run
// is skipped on a developer machine and is an error in CI.
//
// What it does not prove: a Rails boot or a browser. Other lanes own those.
// The plain lane downloads `helder.set` from the Haxelib registry, as the
// guide tells an app author to do.

const { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, statSync, writeFileSync } = require("node:fs");
const { delimiter, dirname, join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { tmpdir } = require("node:os");
const { sha256File } = require("../release/artifact-utils");
const { writeDefaultRailsApp } = require("./lib/default-rails-app");

const root = resolve(__dirname, "..", "..");
const stagedVersion = "0.2.3";
const stagedTag = `v${stagedVersion}`;
const zipPath = join(root, "dist", "reflaxe.ruby-release.zip");
const gemPath = join(root, "dist", "hxruby-release.gem");
const requireBothToolchains = Boolean(process.env.CI);

function fail(message) {
  console.error(`[release-consumer-install] ERROR: ${message}`);
  process.exit(1);
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.error) {
    fail(`${command} did not start: ${result.error.message}`);
  }
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`${command} ${args.join(" ")} failed with status ${result.status}`);
  }
  return result;
}

function findOnPath(command, path) {
  for (const directory of path.split(delimiter)) {
    const candidate = join(directory, command);
    if (directory && existsSync(candidate) && statSync(candidate).isFile()) {
      return candidate;
    }
  }
  return null;
}

// The same test as HXRuby::HaxeLibraries.lix_shim?.
function isLixShim(path) {
  const real = realpathSync(path);
  return real.includes("haxeshim") || readFileSync(real).subarray(0, 4096).toString("latin1").includes("haxeshim");
}

function writeExecutable(path, lines) {
  writeFileSync(path, `${lines.join("\n")}\n`);
  chmodSync(path, 0o755);
}

// Returns the PATH for each toolchain lane, or the reason a lane cannot run.
function toolchainLanes(tempRoot) {
  const path = process.env.PATH ?? "";
  const haxe = findOnPath("haxe", path);
  if (!haxe) {
    fail("haxe is not on PATH");
  }
  if (!isLixShim(haxe)) {
    return [
      { name: "plain", path },
      { name: "lix", skip: "the haxe on PATH is not the lix shim" },
    ];
  }

  // `--run show-version` is the lix shim's own report of the compiler it starts.
  const std = run(haxe, ["--run", "show-version"]).stdout.match(/^-cp (.+)$/m)?.[1];
  const versionDir = std ? dirname(std) : null;
  const plainHaxe = versionDir ? join(versionDir, "haxe") : null;
  const plainHaxelib = versionDir ? join(versionDir, "haxelib") : null;
  if (!plainHaxe || !existsSync(plainHaxe) || !existsSync(plainHaxelib)) {
    return [
      { name: "plain", skip: "the compiler behind the lix shim was not found" },
      { name: "lix", path },
    ];
  }
  // lix keeps Neko, which the Haxelib client needs, beside its Haxe versions.
  // The lix `haxelib` command downloads Neko on its first run, so run it once.
  run("haxelib", ["version"]);
  const nekoRoot = join(dirname(dirname(versionDir)), "neko");
  const neko = nekoLibraryDir(nekoRoot);
  if (!neko) {
    return [
      { name: "plain", skip: `the Neko library was not found under ${nekoRoot}` },
      { name: "lix", path },
    ];
  }
  const plainBin = join(tempRoot, "plain-haxe-bin");
  mkdirSync(plainBin, { recursive: true });
  writeExecutable(join(plainBin, "haxe"), [
    "#!/bin/sh",
    `HAXE_STD_PATH=${JSON.stringify(std)} exec ${JSON.stringify(plainHaxe)} "$@"`,
  ]);
  writeExecutable(join(plainBin, "haxelib"), [
    "#!/bin/sh",
    `DYLD_LIBRARY_PATH=${JSON.stringify(neko)} LD_LIBRARY_PATH=${JSON.stringify(neko)} exec ${JSON.stringify(plainHaxelib)} "$@"`,
  ]);
  return [
    { name: "plain", path: [plainBin, path].join(delimiter) },
    { name: "lix", path },
  ];
}

// The directory that holds libneko. lix puts Neko's files directly in
// ~/haxe/neko on macOS, but in ~/haxe/neko/versions/<version>/ on Linux.
function nekoLibraryDir(nekoRoot) {
  const hasLibrary = (dir) => existsSync(dir) && readdirSync(dir).some((entry) => /^libneko\.(so|dylib)|^libneko\.\d.*\.dylib$/.test(entry));
  if (hasLibrary(nekoRoot)) {
    return nekoRoot;
  }
  const versions = join(nekoRoot, "versions");
  if (!existsSync(versions)) {
    return null;
  }
  const found = readdirSync(versions).sort().reverse().map((entry) => join(versions, entry)).find(hasLibrary);
  return found ?? null;
}

function verifySidecar(artifactPath, hostedFilename, sourceSha) {
  const sidecar = JSON.parse(readFileSync(`${artifactPath}.sha256.json`, "utf8"));
  if (
    sidecar.hostedFilename !== hostedFilename ||
    sidecar.bytes !== statSync(artifactPath).size ||
    sidecar.sha256 !== sha256File(artifactPath) ||
    sidecar.version !== stagedVersion ||
    sidecar.sourceSha !== sourceSha
  ) {
    fail(`the SHA-256 sidecar of ${artifactPath} does not match the built file`);
  }
}

const sourceSha = run("git", ["rev-parse", "HEAD"]).stdout.trim();
const trackedDiff = () => `${run("git", ["diff", "--binary"]).stdout}${run("git", ["diff", "--cached", "--binary"]).stdout}`;
const trackedDiffBefore = trackedDiff();
// Consumer fixtures live outside the repo's .ruby-version ancestry, so retain
// the selected interpreter instead of letting a version manager choose another.
const activeRuby = run("ruby", ["-rrbconfig", "-e", "print RbConfig.ruby"]).stdout.trim();
const activeRake = run(activeRuby, ["-rrubygems", "-e", 'print Gem.bin_path("rake", "rake")']).stdout.trim();
const defaultGemPath = run(activeRuby, ["-rrubygems", "-e", "print Gem.path.join(File::PATH_SEPARATOR)"]).stdout.trim();

// The same builders, with the same identity arguments, as release preparation.
run("node", ["scripts/release/build-haxelib-package.js", stagedVersion, stagedTag, sourceSha]);
run("node", ["scripts/release/build-gem-package.js", stagedVersion, stagedTag, sourceSha]);
verifySidecar(zipPath, `reflaxe.ruby-${stagedVersion}.zip`, sourceSha);
verifySidecar(gemPath, `hxruby-${stagedVersion}.gem`, sourceSha);

const tempRoot = mkdtempSync(join(tmpdir(), "release-consumer-install."));
const results = [];
try {
  const gemHome = join(tempRoot, "gems");
  run("gem", ["install", gemPath, "--local", "--install-dir", gemHome, "--bindir", join(tempRoot, "gem-bin"), "--no-document"], {
    env: { ...process.env, GEM_HOME: gemHome, GEM_PATH: gemHome },
  });
  const gemRoot = join(gemHome, "gems", `hxruby-${stagedVersion}`);

  for (const lane of toolchainLanes(tempRoot)) {
    if (lane.skip) {
      if (requireBothToolchains) {
        fail(`the ${lane.name} toolchain lane cannot run in CI: ${lane.skip}`);
      }
      console.log(`[release-consumer-install] skipped the ${lane.name} lane: ${lane.skip}`);
      continue;
    }

    const appRoot = join(tempRoot, `app-${lane.name}`);
    mkdirSync(appRoot);
    writeDefaultRailsApp(appRoot);
    // GEM_PATH is how this app finds the installed gem; a real app uses its Gemfile.
    const env = {
      ...process.env,
      PATH: lane.path,
      GEM_PATH: [gemHome, defaultGemPath].filter(Boolean).join(delimiter),
    };
    delete env.RUBYLIB;
    const inApp = (command, args, options = {}) => run(command, args, { cwd: appRoot, env, ...options });
    // The generated task file is the whole Rakefile here, so the lane needs no Rails boot.
    const rake = (task, options = {}) => inApp(activeRuby, [activeRake, "-f", "lib/tasks/hxruby.rake", task], options);

    inApp(activeRuby, [join(gemRoot, "scripts", "rails", "app.rb"), "--output", appRoot, "--name", "ConsumerApp"]);
    const lixResolverPath = join(appRoot, "haxe_libraries", "reflaxe.ruby.hxml");
    const lixResolver = existsSync(lixResolverPath) ? readFileSync(lixResolverPath, "utf8") : "";
    if (!lixResolver.includes(`-cp \${SCOPE_DIR}/.haxelib/reflaxe,ruby/${stagedVersion.replaceAll(".", ",")}/src/`)) {
      fail("the generated haxe_libraries/reflaxe.ruby.hxml does not point at the app-local Haxelib package of the release version");
    }

    inApp("haxelib", ["newrepo"]);

    // Before the ZIP is installed, the failure must name the library and the fix.
    const missing = rake("hxruby:compile", { allowFailure: true });
    const missingOutput = `${missing.stdout}\n${missing.stderr}`;
    const expectedFix = `haxelib install ./reflaxe.ruby-${stagedVersion}.zip --skip-dependencies`;
    if (missing.status === 0 || !missingOutput.includes("[hxruby]") || !missingOutput.includes("reflaxe.ruby") || !missingOutput.includes(expectedFix)) {
      process.stdout.write(missingOutput);
      fail(`${lane.name}: a build without the installed ZIP did not name reflaxe.ruby and the install command`);
    }

    inApp("haxelib", ["install", zipPath, "--skip-dependencies", "--quiet"]);
    if (lane.name === "plain") {
      // The one client dependency that neither release file contains. lix
      // downloads it from the install directive in its resolver file.
      const helderVersion = readFileSync(join(appRoot, "haxe_libraries", "helder.set.hxml"), "utf8").match(/^-D helder\.set=(.+)$/m)?.[1];
      if (!helderVersion) {
        fail("the generated haxe_libraries/helder.set.hxml does not declare a version");
      }
      inApp("haxelib", ["install", "helder.set", helderVersion, "--quiet"]);
    }

    rake("hxruby:compile");
    rake("hxruby:compile:client");

    for (const file of [
      "app/controllers/home_controller.rb",
      "app/views/controllers/home/index.html.erb",
      "app/lib/railshx/generated/main.rb",
      "app/javascript/railshx/app.js",
    ]) {
      if (!existsSync(join(appRoot, file))) {
        fail(`${lane.name}: the build did not write ${file}`);
      }
    }
    inApp(activeRuby, ["-c", "app/controllers/home_controller.rb"]);
    const clientModules = run("grep", ["-rl", "data-railshx-client", join(appRoot, "app", "javascript", "railshx")], { allowFailure: true });
    if (clientModules.status !== 0) {
      fail(`${lane.name}: the client build does not contain the starter Boot module`);
    }
    results.push(lane.name);
  }
} finally {
  rmSync(tempRoot, { force: true, recursive: true });
}

if (trackedDiff() !== trackedDiffBefore) {
  fail("the consumer install changed tracked checkout files");
}
if (results.length === 0) {
  fail("no toolchain lane ran");
}
console.log(`[release-consumer-install] OK: server and client targets built from the release files (${results.join(", ")})`);

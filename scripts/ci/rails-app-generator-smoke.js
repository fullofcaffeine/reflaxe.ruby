#!/usr/bin/env node

const { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } = require("node:fs");
const { dirname, join, relative, resolve } = require("node:path");
const { tmpdir } = require("node:os");
const { spawnSync } = require("node:child_process");
const { writeDefaultRailsApp } = require("./lib/default-rails-app");
const { requireRailsRanTests } = require("./lib/rails-test-evidence");
const { sourceMapProblems } = require("./lib/source-map-evidence");

const root = resolve(__dirname, "..", "..");
const tempRoot = mkdtempSync(join(tmpdir(), "railshx-app."));
const ruby = resolveRuby();
const requireRails = process.env.REQUIRE_RAILS === "1" || process.env.CI_REQUIRE_RAILS === "1";
// What `hxruby:test models/starter` compiles to in the app that the existing-app
// install prepares.
const generatedHaxeTest = "test/generated/models/starter_haxe_test.rb";

try {
  // The Rails runtime lanes trust lib/rails-test-evidence.js to tell that
  // Rails ran their tests. Check that module first; the check needs no Rails.
  process.stdout.write(run(process.execPath, [join(root, "scripts", "ci", "rails-test-evidence-check.js")]).stdout);

  run(ruby, [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "app.rb"),
    "--output",
    tempRoot,
    "--name",
    "TypedTasks",
    "--source",
    "app_haxe",
    "--main",
    "Boot",
    "--rails-output-root",
    "engines/blog/app/haxe_gen",
  ]);

  expectFile("build.hxml", [
    "-lib reflaxe.ruby",
    "-D ruby_output=.",
    "-D reflaxe_ruby_rails",
    "-D reflaxe_ruby_rails_output_root=engines/blog/app/haxe_gen",
    "-cp app_haxe",
    '--macro reflaxe.ruby.AppSources.include("app_haxe", ["client", "tools"])',
    // Compiles the Haxe-authored tests under test_haxe/. See
    // expectGeneratedHaxeTestRuns for the proof that Rails then runs them.
    '--macro include("test_haxe")',
    "-main Boot",
  ]);
  expectFile("app_haxe/Boot.hx", [
    "class Boot",
    "static function main() {}",
  ]);
  expectFile("app_haxe/controllers/HomeController.hx", [
    "package controllers;",
    "@:railsController",
    "class HomeController extends rails.action_controller.Base",
    'renderView(HomeIndexView, {appName: "TypedTasks"}, {layout: ApplicationLayoutView});',
  ]);
  expectFile("app_haxe/views/ApplicationLayoutView.hx", [
    "package views;",
    '@:railsTemplate("layouts/application")',
    "<csrf_meta_tags />",
    "<rails_yield />",
  ]);
  expectFile("app_haxe/views/HomeIndexView.hx", [
    "package views;",
    '@:railsTemplate("controllers/home/index")',
    "${appName}",
    "bin/railshx-dev",
  ]);
  expectFile("app_haxe/routes/AppRoutes.hx", [
    "package routes;",
    "@:railsRoutes",
    "root(to(HomeController, index));",
  ]);
  expectFile("build-client.hxml", [
    "-lib railshx.client",
    "-lib genes",
    "--macro genes.Generator.use()",
    "-main client.Boot",
    "-js app/javascript/railshx/app.js",
    "-D js-source-map",
    "-D source-map-content",
    "-D js-unflatten",
  ]);
  expectFile(".haxerc", [
    '"version": "4.3.7"',
    '"resolveLibs": "scoped"',
  ]);
  expectFile("haxe_libraries/genes.hxml", [
    "${HXRUBY_GEM_ROOT}/vendor/genes/src",
    "-lib helder.set",
    "-D genes=0.4.14",
  ]);
  expectFile("haxe_libraries/reflaxe.ruby.hxml", [
    "-cp ${SCOPE_DIR}/.haxelib/reflaxe,ruby/0,0,0/src/",
    "-D reflaxe.ruby=0.0.0",
    "--macro reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro reflaxe.ruby.CompilerInit.Start()",
  ]);
  expectFile("haxe_libraries/railshx.client.hxml", [
    "${HXRUBY_GEM_ROOT}/std",
    "-D railshx.client=",
    "--macro rails.macros.HotwireContractMacro.enable()",
  ]);
  expectFile("haxe_libraries/helder.set.hxml", [
    "haxelib:/helder.set#0.3.1",
    "-D helder.set=0.3.1",
  ]);
  expectFile("app_haxe/client/Boot.hx", [
    "package client;",
    "TypedTasks RailsHx client boot",
  ]);
  expectFile("app/javascript/application.js", [
    'import "@hotwired/turbo-rails"',
    'import "railshx/app"',
  ]);
  expectFile("app/assets/stylesheets/application.css", [
    "RailsHx app stylesheet",
  ]);
  expectFile("config/importmap.rb", [
    'pin "@hotwired/turbo-rails", to: "turbo.min.js"',
    'pin "railshx/app", to: "railshx/app.js"',
    'pin_all_from "app/javascript/railshx", under: "railshx"',
  ]);
  expectFile("app_haxe/routes/Routes.hx", [
    "package routes;",
    "extern class Routes",
  ]);
  expectFile("docs/railshx/gem_layers.md", [
    "RailsHx Gem Layers",
    "Run a deterministic inventory before asking an LLM for help.",
    "bundle add devise",
    "bundle exec rake hxruby:test",
    "bin/rails generate hxruby:adopt --gem devise --discover",
    "bin/rails generate hxruby:adopt --gem devise --write contracts",
    "Any capable model can do this step.",
    "/docs/railshx-devisehx-design.md",
    "Uncertain APIs should stay review-marked",
    "login/logout/login-as-guest",
  ]);
  // The gem-layer guide must stay model-neutral and must not name a prompt
  // file, because no generator emits one.
  expectFileOmits("docs/railshx/gem_layers.md", ["GPT", "gpt55"]);
  expectFile("docs/railshx/hotwire.md", [
    "RailsHx Typed Hotwire Scaffold",
    "bin/rails generate hxruby:scaffold Message body:string! --hotwire",
    "haxe hotwire-hooks.hxml",
    "@:hotwireHooks",
    "@:hotwireContract",
    "ActionCable::TestHelper",
    "Playwright without copying literals",
    "currently Minitest-only",
  ]);
  expectFile("lib/tasks/hxruby.rake", [
    'require "hxruby/tasks"',
  ]);
  // The compiler emits config/initializers/hxruby_autoload.rb for a custom
  // output root, so the install must not add a second autoload file.
  if (existsSync(join(tempRoot, "config", "initializers", "railshx_autoload.rb"))) {
    fail("the legacy output root must not get the Rails-native autoload initializer");
  }
  expectFile("AGENTS.md", [
    "bundle exec rake hxruby:dev",
    "builds server/client once",
    "hxruby:db:migrate",
    "hxruby:db:prepare",
    "hxruby:test",
    "hxruby:rails TASK=zeitwerk:check",
    "request.format().json()",
    "response.status()",
    "Target-shaped Haxe is valid when intentional",
    "bundle exec rake hxruby:trace FORMAT=json < trace.txt",
    "The client build writes a source map beside each module",
    // This run uses a custom output root, which selects the legacy layout.
    "generated Ruby in `engines/blog/app/haxe_gen/**`",
    "## Reading A Compile Error",
    "app_haxe/controllers/HomeController.hx:12: characters 5-20 : message",
    "Read the `[hxruby] hint:` line after them",
    "-D message.reporting=pretty",
    "## Common Slips",
    "bundle exec rake hxruby:gen:routes",
    "Template.of(HomeIndexView)",
    "DSLs must be valid Haxe",
    "## Escape Hatches To Avoid",
    "`Template.external(",
    "`SafeUrl.unchecked(value)`",
    "`@:railsAllowRawErb`",
    "Raw SQL strings",
    "`Dynamic`",
    "`cast`",
    "`untyped __ruby__(...)`",
    "/docs/agent-workflow.md",
  ]);
  expectFile("CLAUDE.md", [
    "@AGENTS.md",
    "## Claude Code notes",
    "bundle exec rake hxruby:check",
  ]);
  expectFormatterSkipsViews();
  expectFile("Procfile.railshx.dev", [
    "dev: bundle exec rake hxruby:dev",
  ]);
  expectFile("bin/railshx-dev", [
    "exec bundle exec rake hxruby:dev",
  ]);
  expectFile("bin/railshx-prod", [
    'export RAILS_ENV="${RAILS_ENV:-production}"',
    'export SECRET_KEY_BASE_DUMMY="${SECRET_KEY_BASE_DUMMY:-1}"',
    "bundle exec rake hxruby:production",
  ]);
  expectManifest([
    ["app_haxe/Boot.hx", "haxe_source", "hxruby:install"],
    ["app_haxe/controllers/HomeController.hx", "haxe_source", "hxruby:install"],
    ["app_haxe/routes/AppRoutes.hx", "haxe_source", "hxruby:install"],
    ["app_haxe/routes/Routes.hx", "haxe_source", "hxruby:install"],
    ["app_haxe/views/ApplicationLayoutView.hx", "haxe_source", "hxruby:install"],
    ["app_haxe/views/HomeIndexView.hx", "haxe_source", "hxruby:install"],
    [".haxerc", "haxe_config", "hxruby:install"],
    ["haxe_libraries/reflaxe.ruby.hxml", "haxe_dependency", "hxruby:install"],
    ["haxe_libraries/railshx.client.hxml", "haxe_dependency", "hxruby:install"],
    ["haxe_libraries/genes.hxml", "haxe_dependency", "hxruby:install"],
    ["haxe_libraries/helder.set.hxml", "haxe_dependency", "hxruby:install"],
    ["docs/railshx/gem_layers.md", "docs", "hxruby:install"],
    ["docs/railshx/hotwire.md", "docs", "hxruby:install"],
    ["config/importmap.rb", "rails_config", "hxruby:install"],
    ["bin/railshx-dev", "bin_script", "hxruby:install"],
    ["AGENTS.md", "app_scaffold", "hxruby:install"],
    ["CLAUDE.md", "app_scaffold", "hxruby:install"],
    ["hxformat.json", "haxe_config", "hxruby:install"],
  ]);
  compileGeneratedStarter();

  run(ruby, [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "app.rb"),
    "--output",
    tempRoot,
    "--name",
    "TypedTasks",
    "--source",
    "app_haxe",
    "--main",
    "Boot",
    "--rails-output-root",
    "engines/blog/app/haxe_gen",
  ]);

  const collisionRoot = mkdtempSync(join(tmpdir(), "railshx-app-collision."));
  try {
    writeFileSync(join(collisionRoot, "build.hxml"), "# hand-written build file\n");
    const overwrite = spawnSync(ruby, [
      "-I",
      join(root, "lib"),
      join(root, "scripts", "rails", "app.rb"),
      "--output",
      collisionRoot,
    ], {
      cwd: root,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
  if (overwrite.status === 0 || !overwrite.stderr.includes("Refusing to overwrite non-RailsHx-owned file")) {
      process.stdout.write(overwrite.stdout);
      process.stderr.write(overwrite.stderr);
      fail("rails app generator did not protect non-owned existing files");
    }
  } finally {
    rmSync(collisionRoot, { force: true, recursive: true });
  }

  expectUserFileProtection("CLAUDE.md", "# My own Claude notes\n", (text) => `${text}\n- A note that the user added.\n`);
  expectUserFileProtection("hxformat.json", "{}\n", (text) => text.replace("node_modules", "vendor"));
  expectExistingRailsAppInstall();
  expectPreflightLeavesNoHalfInstall();

  expectRouteMode("snippet", {
    appRoutes: false,
    routesExtern: true,
    snippetDoc: true,
  });
  expectRouteMode("rails", {
    appRoutes: false,
    routesExtern: true,
    snippetDoc: false,
  });
  expectRouteMode("none", {
    appRoutes: false,
    routesExtern: false,
    snippetDoc: false,
  });

  expectScaffoldAndOutputRoles();
} finally {
  rmSync(tempRoot, { force: true, recursive: true });
}

console.log("[rails-app-generator] OK");

function expectManifest(entries) {
  const manifestPath = join(tempRoot, ".railshx", "manifest.json");
  if (!existsSync(manifestPath)) {
    fail("missing RailsHx manifest");
  }
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  if (manifest.version !== 1) {
    fail(`unexpected manifest version: ${manifest.version}`);
  }
  for (const [output, kind, source] of entries) {
    const entry = manifest.outputs.find((candidate) => candidate.output === output);
    if (!entry) {
      fail(`manifest missing output: ${output}`);
    }
    if (entry.kind !== kind || entry.source !== source || !entry.sha256) {
      fail(`manifest entry for ${output} has wrong metadata`);
    }
  }
}

// The manifest at this point is a real one: generator entries from the install
// and compiler entries from `compileGeneratedStarter`. Scaffolds (sources,
// config, guidance) are user-owned after generation, so `hxruby:check` must
// accept edits to them and `hxruby:clean` must keep them. Compiler output is
// the opposite: its drift fails the check and the cleanup removes it.
function expectScaffoldAndOutputRoles() {
  const manifestPath = join(tempRoot, ".railshx", "manifest.json");
  const before = JSON.parse(readFileSync(manifestPath, "utf8")).outputs;
  const isCompilerOutput = (entry) => entry.source === "reflaxe.ruby:compile" || entry.source.startsWith("@:rails");
  const compiled = before.filter(isCompilerOutput).map((entry) => entry.output);
  const scaffolds = before.filter((entry) => !isCompilerOutput(entry)).map((entry) => entry.output);
  const compiledRuby = compiled.find((output) => output.endsWith(".rb"));
  if (!compiledRuby || !compiled.some((output) => output.endsWith(".erb"))) {
    fail("the compiled starter recorded no Ruby or ERB output in the manifest");
  }
  for (const required of ["build.hxml", ".haxerc", "AGENTS.md", "CLAUDE.md", "hxformat.json", "haxe_libraries/genes.hxml", "app_haxe/Boot.hx", "app_haxe/client/Boot.hx", "app_haxe/routes/Routes.hx"]) {
    if (!scaffolds.includes(required)) {
      fail(`the install did not record the scaffold ${required}`);
    }
  }
  const task = (expression, env = {}) => spawnSync(ruby, ["-I", join(root, "lib"), "-e", `require 'hxruby/tasks'; ${expression}`], {
    cwd: tempRoot,
    env: { ...process.env, ...env },
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  const check = () => task("HXRuby::Tasks.validate_generated_artifacts_for_check");

  const untouched = check();
  if (untouched.status !== 0 || untouched.stdout.includes("INFO")) {
    fail(`artifact check of an untouched app failed or reported scaffold changes:\n${untouched.stdout}${untouched.stderr}`);
  }

  // The documented loop: edit generator-written sources, then run the check.
  const editedSource = join(tempRoot, "app_haxe", "client", "Boot.hx");
  const editedContent = `${readFileSync(editedSource, "utf8")}// edited by the app author\n`;
  writeFileSync(editedSource, editedContent);
  appendFileSync(join(tempRoot, "AGENTS.md"), "\n- A rule that the app author added.\n");
  rmSync(join(tempRoot, "docs", "railshx", "hotwire.md"));
  const afterEdits = check();
  if (afterEdits.status !== 0) {
    fail(`artifact check failed after edits to scaffolded files:\n${afterEdits.stdout}${afterEdits.stderr}`);
  }
  if (!afterEdits.stdout.includes("[hxruby:check] INFO: 2 scaffolded file(s) edited and 1 removed since generation")) {
    fail(`artifact check did not report the scaffold changes as information:\n${afterEdits.stdout}`);
  }

  // A hand edit of compiled output is still the error it was.
  const compiledPath = join(tempRoot, compiledRuby);
  const compiledContent = readFileSync(compiledPath, "utf8");
  writeFileSync(compiledPath, `${compiledContent}# hand edit\n`);
  const afterOutputEdit = check();
  if (afterOutputEdit.status === 0 || !afterOutputEdit.stderr.includes(`manifest output checksum drifted: ${compiledRuby}`)) {
    fail(`artifact check accepted a hand-edited generated Ruby file:\n${afterOutputEdit.stdout}${afterOutputEdit.stderr}`);
  }
  const blockedClean = task("HXRuby::Tasks.clean");
  if (blockedClean.status === 0 || !blockedClean.stderr.includes("Refusing to clean modified RailsHx output") || !existsSync(join(tempRoot, compiled[0]))) {
    fail("hxruby:clean did not stop on a hand-edited generated Ruby file");
  }
  writeFileSync(compiledPath, compiledContent);

  writeFileSync(join(tempRoot, "hand_written.rb"), "# app-owned file\n");
  const dryRun = task("HXRuby::Tasks.clean", { DRY_RUN: "1" });
  if (dryRun.status !== 0 || !dryRun.stdout.includes(`[hxruby:clean] would remove ${compiledRuby}`)) {
    fail(`hxruby:clean DRY_RUN=1 did not list the generated output:\n${dryRun.stdout}${dryRun.stderr}`);
  }
  if (compiled.some((output) => !existsSync(join(tempRoot, output))) || readFileSync(manifestPath, "utf8") !== `${JSON.stringify({ version: 1, outputs: before }, null, 2)}\n`) {
    fail("hxruby:clean DRY_RUN=1 changed the app");
  }

  const clean = task("HXRuby::Tasks.clean");
  if (clean.status !== 0) {
    fail(`hxruby:clean failed:\n${clean.stdout}${clean.stderr}`);
  }
  for (const output of compiled) {
    if (existsSync(join(tempRoot, output))) {
      fail(`hxruby:clean kept generated output: ${output}`);
    }
  }
  // Reflaxe's file list must forget the cleaned paths: a listed path counts
  // as compiler output, so a file written by hand there would be overwritten.
  const reflaxeList = join(tempRoot, "_GeneratedFiles.json");
  if (existsSync(reflaxeList)) {
    const listed = JSON.parse(readFileSync(reflaxeList, "utf8")).filesGenerated || [];
    const stale = listed.filter((file) => compiled.includes(String(file).replace(/^\.\//, "")));
    if (stale.length > 0) {
      fail(`hxruby:clean left cleaned paths in _GeneratedFiles.json: ${stale.join(", ")}`);
    }
  }
  for (const output of [...scaffolds, "hand_written.rb"]) {
    if (output !== "docs/railshx/hotwire.md" && !existsSync(join(tempRoot, output))) {
      fail(`hxruby:clean removed a scaffolded or app-owned file: ${output}`);
    }
  }
  if (readFileSync(editedSource, "utf8") !== editedContent) {
    fail("hxruby:clean changed an edited scaffold");
  }
  const after = JSON.parse(readFileSync(manifestPath, "utf8")).outputs.map((entry) => entry.output);
  if (JSON.stringify(after) !== JSON.stringify(scaffolds)) {
    fail("hxruby:clean did not keep exactly the scaffold entries in the manifest");
  }

  // An edited starter stays user-owned after hxruby:clean: a rerun of the
  // install keeps it and says so, instead of replacing it.
  const installArgs = ["-I", join(root, "lib"), join(root, "scripts", "rails", "app.rb"), "--output", tempRoot, "--name", "TypedTasks", "--source", "app_haxe", "--main", "Boot", "--rails-output-root", "engines/blog/app/haxe_gen"];
  const installOptions = { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] };
  const rerun = spawnSync(ruby, installArgs, installOptions);
  if (rerun.status !== 0 || !rerun.stdout.includes("Kept the existing app_haxe/client/Boot.hx.") || readFileSync(editedSource, "utf8") !== editedContent) {
    fail(`the install generator did not keep an edited starter after hxruby:clean:\n${rerun.stdout}${rerun.stderr}`);
  }

  // A scaffold that the install always owns, such as build.hxml, is still
  // refused when edited, and the edit stays in place.
  const editedScaffold = join(tempRoot, "build.hxml");
  const scaffoldContent = readFileSync(editedScaffold, "utf8");
  const editedScaffoldContent = `${scaffoldContent}# edited by the app author\n`;
  writeFileSync(editedScaffold, editedScaffoldContent);
  const refused = spawnSync(ruby, installArgs, installOptions);
  if (refused.status === 0 || !refused.stderr.includes("Refusing to overwrite modified RailsHx output") || readFileSync(editedScaffold, "utf8") !== editedScaffoldContent) {
    fail(`the install generator did not refuse an edited build.hxml after hxruby:clean:\n${refused.stdout}${refused.stderr}`);
  }
  writeFileSync(editedScaffold, scaffoldContent);
}

function expectFile(relativePath, expectedParts) {
  const path = join(tempRoot, relativePath);
  if (!existsSync(path)) {
    fail(`missing generated file: ${relativePath}`);
  }
  const content = readFileSync(path, "utf8");
  for (const expected of expectedParts) {
    if (!content.includes(expected)) {
      fail(`${relativePath} missing expected content: ${expected}`);
    }
  }
}

function expectFileOmits(relativePath, forbiddenParts) {
  const content = readFileSync(join(tempRoot, relativePath), "utf8");
  for (const forbidden of forbiddenParts) {
    if (content.includes(forbidden)) {
      fail(`${relativePath} contains stale content: ${forbidden}`);
    }
  }
}

// The formatter breaks the HHX fragment `<>...</>`, so it must leave out the views and nothing else.
function expectFormatterSkipsViews() {
  const { excludes } = JSON.parse(readFileSync(join(tempRoot, "hxformat.json"), "utf8"));
  const skips = (path) => excludes.some((pattern) => new RegExp(pattern).test(path));
  if (!skips("app_haxe/views/HomeIndexView.hx") || !skips("app_haxe/views/todos/RowView.hx")) {
    fail("hxformat.json does not exclude the views");
  }
  if (skips("app_haxe/controllers/HomeController.hx") || skips("app_haxe/models/Review.hx")) {
    fail("hxformat.json excludes a file that is no view");
  }
}

// CLAUDE.md and hxformat.json are the user's own configuration. The generator
// must keep a hand-written file (even with --force) and a generated file that
// the user has changed, and the rest of the install must still complete.
function expectUserFileProtection(name, userContent, change) {
  const appRoot = mkdtempSync(join(tmpdir(), "railshx-app-user-file."));
  const path = join(appRoot, name);
  const generate = (extraArgs = []) => run(ruby, [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "app.rb"),
    "--output",
    appRoot,
    ...extraArgs,
  ]);
  try {
    writeFileSync(path, userContent);
    for (const extraArgs of [[], ["--force"]]) {
      const result = generate(extraArgs);
      if (readFileSync(path, "utf8") !== userContent) {
        fail(`rails app generator overwrote a user ${name} (args: ${extraArgs.join(" ") || "none"})`);
      }
      if (!result.stdout.includes(`Kept the existing ${name}`)) {
        fail(`rails app generator did not report the kept ${name}`);
      }
    }
    const manifest = JSON.parse(readFileSync(join(appRoot, ".railshx", "manifest.json"), "utf8"));
    if (manifest.outputs.some((entry) => entry.output === name)) {
      fail(`rails app generator recorded a user ${name} as RailsHx-owned`);
    }
    // The default layout is Rails-native, so the guidance must not name the
    // legacy output root.
    const agents = readFileSync(join(appRoot, "AGENTS.md"), "utf8");
    if (!agents.includes("app/lib/railshx/generated/**") || agents.includes("app/haxe_gen")) {
      fail("default-layout AGENTS.md does not describe the Rails-native generated paths");
    }

    rmSync(path);
    generate();
    const changed = change(readFileSync(path, "utf8"));
    writeFileSync(path, changed);
    generate();
    if (readFileSync(path, "utf8") !== changed) {
      fail(`rails app generator replaced a generated ${name} that the user had changed`);
    }
  } finally {
    rmSync(appRoot, { force: true, recursive: true });
  }
}

function expectRouteMode(mode, expected) {
  const routeModeRoot = mkdtempSync(join(tmpdir(), `railshx-app-${mode}.`));
  try {
    run(ruby, [
      "-I",
      join(root, "lib"),
      join(root, "scripts", "rails", "app.rb"),
      "--output",
      routeModeRoot,
      "--name",
      "RouteMode",
      "--routes",
      mode,
    ]);
    const appRoutes = existsSync(join(routeModeRoot, "src_haxe", "routes", "AppRoutes.hx"));
    const routesExtern = existsSync(join(routeModeRoot, "src_haxe", "routes", "Routes.hx"));
    const snippetDoc = existsSync(join(routeModeRoot, "docs", "railshx", "routes.md"));
    if (appRoutes !== expected.appRoutes) {
      fail(`--routes=${mode} AppRoutes presence mismatch`);
    }
    if (routesExtern !== expected.routesExtern) {
      fail(`--routes=${mode} Routes.hx presence mismatch`);
    }
    if (snippetDoc !== expected.snippetDoc) {
      fail(`--routes=${mode} route snippet doc presence mismatch`);
    }
  } finally {
    rmSync(routeModeRoot, { force: true, recursive: true });
  }
}

// Compiles the generated build.hxml against this checkout instead of an
// installed reflaxe.ruby library.
function compileServerBuild(appRoot) {
  const original = readFileSync(join(appRoot, "build.hxml"), "utf8");
  const localBuild = original
    .split(/\r?\n/)
    .filter((line) => line !== "-lib reflaxe.ruby")
    .join("\n");
  writeFileSync(join(appRoot, "build.local.hxml"), `${localBuild}\n`);
  run("haxe", [
    "build.local.hxml",
    "-cp",
    join(root, "std"),
    "-cp",
    join(root, "std", "ruby", "_std"),
    "-cp",
    join(root, "src"),
    "-cp",
    join(root, "vendor", "reflaxe", "src"),
  ], { cwd: appRoot });
}

// Reads every file below a directory, so two states can be compared byte for byte.
function readTree(directory) {
  const out = {};
  const walk = (current) => {
    for (const entry of readdirSync(current).sort()) {
      const path = join(current, entry);
      if (statSync(path).isDirectory()) {
        walk(path);
      } else {
        out[relative(directory, path)] = readFileSync(path, "utf8");
      }
    }
  };
  walk(directory);
  return out;
}

function changedFiles(before, after) {
  return [...new Set([...Object.keys(before), ...Object.keys(after)])].filter((file) => before[file] !== after[file]);
}

// haxe_ruby-5ef1.28 and haxe_ruby-5ef1.29: install into a default Rails 8.1
// app. The install must complete, keep every Rails-owned file, change nothing
// on a second run, and leave an app that compiles and passes zeitwerk:check.
function expectExistingRailsAppInstall() {
  const appRoot = mkdtempSync(join(tmpdir(), "railshx-app-existing."));
  const install = (extraArgs = []) => run(ruby, [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "app.rb"),
    "--output",
    appRoot,
    "--name",
    "ExistingApp",
    ...extraArgs,
  ]);
  const read = (relativePath) => readFileSync(join(appRoot, relativePath), "utf8");
  try {
    const original = writeDefaultRailsApp(appRoot);
    const importmapAddition = [
      "",
      "# RailsHx client modules (added by hxruby:install).",
      'pin "railshx/app", to: "railshx/app.js"',
      'pin_all_from "app/javascript/railshx", under: "railshx"',
      "",
    ].join("\n");
    const expectRailsOwnedIntact = (label) => {
      for (const [file, content] of Object.entries(original)) {
        const expected = file === "config/importmap.rb" ? content + importmapAddition : content;
        if (read(file) !== expected) {
          fail(`${label} changed the Rails-owned ${file}`);
        }
      }
    };

    const first = install();
    expectRailsOwnedIntact("install");
    for (const notice of [
      "Kept the existing AGENTS.md. The RailsHx agent rules are in docs/railshx/agent_rules.md",
      "Kept the existing app/javascript/application.js.",
      'import "railshx/app"',
      "Kept the existing app/assets/stylesheets/application.css.",
      "Added the RailsHx client pins to config/importmap.rb.",
      "Kept the Rails-owned app/views/layouts/application.html.erb.",
      "config/routes.rb stays Rails-owned (--routes rails).",
    ]) {
      if (!first.stdout.includes(notice)) {
        process.stdout.write(first.stdout);
        fail(`install into an existing app did not print the notice: ${notice}`);
      }
    }
    for (const file of [
      "build.hxml",
      "build-client.hxml",
      "src_haxe/controllers/HomeController.hx",
      "src_haxe/views/HomeIndexView.hx",
      "src_haxe/routes/Routes.hx",
      "docs/railshx/agent_rules.md",
      "config/initializers/railshx_autoload.rb",
      "lib/tasks/hxruby.rake",
      "bin/railshx-prod",
      "CLAUDE.md",
      "hxformat.json",
    ]) {
      if (!existsSync(join(appRoot, file))) {
        fail(`install into an existing app did not write ${file}`);
      }
    }
    // The starter must not claim the Rails-owned layout or routes: the compile
    // would refuse to replace them.
    for (const file of ["src_haxe/views/ApplicationLayoutView.hx", "src_haxe/routes/AppRoutes.hx"]) {
      if (existsSync(join(appRoot, file))) {
        fail(`install into an existing app wrote ${file} for a Rails-owned artifact`);
      }
    }
    if (read("src_haxe/controllers/HomeController.hx").includes("ApplicationLayoutView")) {
      fail("the starter sources refer to a Haxe layout in an app with a Rails-owned layout");
    }
    if (!read("docs/railshx/agent_rules.md").includes("# RailsHx App Agent Instructions") || !read("CLAUDE.md").includes("@docs/railshx/agent_rules.md")) {
      fail("the agent rules were not written beside a kept AGENTS.md");
    }
    const initializer = read("config/initializers/railshx_autoload.rb");
    for (const expected of [
      "# Generated by RailsHx.",
      'railshx_generated_root = Rails.root.join("app/lib/railshx/generated")',
      'railshx_runtime_root = Rails.root.join("app/lib/railshx/runtime")',
      "Rails.autoloaders.main.ignore(railshx_runtime_root)",
      "Rails.autoloaders.main.push_dir(railshx_generated_root) if railshx_generated_root.directory?",
    ]) {
      if (!initializer.includes(expected)) {
        fail(`config/initializers/railshx_autoload.rb is missing: ${expected}`);
      }
    }
    const manifest = JSON.parse(read(".railshx/manifest.json"));
    const owned = new Set(manifest.outputs.map((entry) => entry.output));
    for (const file of Object.keys(original)) {
      if (owned.has(file)) {
        fail(`the manifest records the Rails-owned ${file} as RailsHx-owned`);
      }
    }
    if (!owned.has("config/initializers/railshx_autoload.rb")) {
      fail("the manifest does not record config/initializers/railshx_autoload.rb");
    }

    // A second run, and a run with --force, change nothing.
    const installed = readTree(appRoot);
    for (const extraArgs of [[], ["--force"]]) {
      install(extraArgs);
      const changed = changedFiles(installed, readTree(appRoot));
      if (changed.length !== 0) {
        fail(`a second install (args: ${extraArgs.join(" ") || "none"}) changed: ${changed.join(", ")}`);
      }
    }

    // An edit to a starter source survives a later install.
    const controllerPath = join(appRoot, "src_haxe", "controllers", "HomeController.hx");
    const edited = `${installed["src_haxe/controllers/HomeController.hx"]}// edited by the app author\n`;
    writeFileSync(controllerPath, edited);
    const rerun = install();
    if (readFileSync(controllerPath, "utf8") !== edited || !rerun.stdout.includes("Kept the existing src_haxe/controllers/HomeController.hx.")) {
      fail("a later install replaced an edited starter source");
    }
    writeFileSync(controllerPath, installed["src_haxe/controllers/HomeController.hx"]);

    // haxe_ruby-z3lb.17: a test from `hxruby:test` must reach `bin/rails test`.
    // Nothing imports it, so only the `include("test_haxe")`
    // line of build.hxml makes the compiler emit it. Before that line, this
    // compile passed and wrote no test file.
    run(ruby, ["-I", join(root, "lib"), join(root, "scripts", "rails", "test.rb"), "models/starter", "--output", appRoot]);
    if (!existsSync(join(appRoot, "test_haxe", "models", "StarterHaxeTest.hx"))) {
      fail("hxruby:test did not write test_haxe/models/StarterHaxeTest.hx");
    }
    // haxe_ruby-o91i.17: the watcher must find that directory in the generated
    // build.hxml, which names it only in the `include` macro.
    run(ruby, ["-I", join(root, "lib"), "-rhxruby/development_watcher", "-e", `
      paths = HXRuby::DevelopmentWatcher.discover_build_inputs("build.hxml", root: Dir.pwd)
      abort("the watcher does not watch test_haxe: #{paths.inspect}") unless paths.include?(File.expand_path("test_haxe"))
    `], { cwd: appRoot });

    // Nothing refers to this service, as in Rails. The build compiles it, and
    // Zeitwerk finds it in `app/lib/railshx/generated`. There is no main class.
    mkdirSync(join(appRoot, "src_haxe", "services"), { recursive: true });
    writeFileSync(join(appRoot, "src_haxe", "services", "Greeter.hx"),
      'package services;\n\nclass Greeter {\n\tpublic static function greet(name:String):String {\n\t\treturn "Hello " + name;\n\t}\n}\n');
    if (existsSync(join(appRoot, "src_haxe", "Main.hx")) || read("build.hxml").includes("-main")) {
      fail("the install wrote a main class without --main");
    }

    compileServerBuild(appRoot);
    expectRailsOwnedIntact("the server compile");
    for (const file of [
      "app/controllers/home_controller.rb",
      "app/views/controllers/home/index.html.erb",
      "app/lib/railshx/generated/services/greeter.rb",
      generatedHaxeTest,
    ]) {
      if (!existsSync(join(appRoot, file))) {
        fail(`the starter compile in an existing app did not emit ${file}`);
      }
    }
    expectZeitwerkCheck(appRoot);
  } finally {
    rmSync(appRoot, { force: true, recursive: true });
  }
}

// Runs the generated Haxe-authored test in the installed app, the way
// `bin/rails test` does, and requires the Minitest line that shows it passed.
// A `rails new` app has test/test_helper.rb; the fixture app gets the part of
// it that needs no database.
function expectGeneratedHaxeTestRuns(appRoot, spawnOptions) {
  mkdirSync(join(appRoot, "test"), { recursive: true });
  writeFileSync(join(appRoot, "test", "test_helper.rb"), [
    'ENV["RAILS_ENV"] ||= "test"',
    'require_relative "../config/environment"',
    'require "rails/test_help"',
    "",
  ].join("\n"));
  const result = spawnSync(ruby, ["-Itest", generatedHaxeTest, "-v"], {
    ...spawnOptions,
    cwd: appRoot,
    env: { ...spawnOptions.env, RAILS_ENV: "test" },
  });
  const output = `${result.stdout}${result.stderr}`;
  if (result.status !== 0) {
    process.stdout.write(output);
    fail(`the Haxe-authored test ${generatedHaxeTest} failed in an app that hxruby:install prepared`);
  }
  requireRailsRanTests({ label: "rails-app-generator", appDir: appRoot, requiredFiles: [generatedHaxeTest], onlyFiles: [generatedHaxeTest], output });
}

// Runs the Rails task `zeitwerk:check` in the installed app. Then it removes
// the generated initializer and runs the task again, to prove that the pass
// depends on that file. Only a real Rails boot can show this, so the step
// needs the Rails gems. REQUIRE_RAILS=1 (set by test:rails-runtime) installs
// them and makes the step mandatory.
// Between the two runs, the same Rails bundle runs the Haxe-authored test that
// the app compiled (expectGeneratedHaxeTestRuns).
function expectZeitwerkCheck(appRoot) {
  const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
  const railsVersion = supportMatrix.railsHx.verifiedRuntime.railsVersion;
  const bundleDir = join(root, "test", ".generated", "rails_app_generator_bundle");
  mkdirSync(bundleDir, { recursive: true });
  const gemfile = join(bundleDir, "Gemfile");
  writeFileSync(gemfile, ['source "https://rubygems.org"', "", `gem "rails", "${railsVersion}"`, ""].join("\n"));
  const env = { ...process.env, BUNDLE_GEMFILE: gemfile, RAILS_ENV: "development" };
  const spawnOptions = { env, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] };
  // Bundler runs from the repository root, where the version manager selects
  // the same Ruby that `ruby` was resolved to.
  const bundle = (args) => spawnSync("bundle", args, { ...spawnOptions, cwd: root });
  // Resolve from the installed gems first. Without a lockfile, `bundle check`
  // asks for the newest version of each dependency and fails on a machine
  // that has a complete, slightly older Rails install.
  bundle(["lock", "--local"]);
  if (bundle(["check"]).status !== 0) {
    if (!requireRails) {
      console.log(`[rails-app-generator] Rails ${railsVersion} is not installed; skipped zeitwerk:check in the installed app.`);
      console.log("[rails-app-generator] Set REQUIRE_RAILS=1 to install it and make the check mandatory.");
      return;
    }
    console.log(`[rails-app-generator] Installing Rails ${railsVersion} because REQUIRE_RAILS=1.`);
    const installGems = bundle(["install"]);
    if (installGems.status !== 0) {
      process.stdout.write(installGems.stdout);
      process.stderr.write(installGems.stderr);
      fail("bundle install failed for zeitwerk:check");
    }
  }
  // The same steps as `bin/rails zeitwerk:check`, run with the resolved Ruby.
  const zeitwerkCheck = () => spawnSync(ruby, [
    "-e",
    'require "./config/application"; Rails.application.load_tasks; Rake::Task["zeitwerk:check"].invoke',
  ], { ...spawnOptions, cwd: appRoot });

  const check = zeitwerkCheck();
  if (check.status !== 0 || !check.stdout.includes("All is good!")) {
    process.stdout.write(check.stdout);
    process.stderr.write(check.stderr);
    fail("zeitwerk:check failed in an app that hxruby:install prepared");
  }
  expectGeneratedHaxeTestRuns(appRoot, spawnOptions);
  rmSync(join(appRoot, "config", "initializers", "railshx_autoload.rb"));
  const withoutInitializer = zeitwerkCheck();
  if (withoutInitializer.status === 0 || !`${withoutInitializer.stdout}${withoutInitializer.stderr}`.includes("Railshx::Generated::Services")) {
    process.stdout.write(withoutInitializer.stdout);
    process.stderr.write(withoutInitializer.stderr);
    fail("zeitwerk:check passed without config/initializers/railshx_autoload.rb, so it does not prove the autoload wiring");
  }
  console.log(`[rails-app-generator] zeitwerk:check passed with Rails ${railsVersion} in the installed app.`);
}

// A scaffold file that RailsHx does not own stops the install before the first
// write. Before the preflight, the install reached this file after it had
// written the Haxe side, which left a half-installed app.
function expectPreflightLeavesNoHalfInstall() {
  const appRoot = mkdtempSync(join(tmpdir(), "railshx-app-preflight."));
  try {
    writeDefaultRailsApp(appRoot);
    mkdirSync(join(appRoot, "lib", "tasks"), { recursive: true });
    writeFileSync(join(appRoot, "lib", "tasks", "hxruby.rake"), "# hand-written task file\n");
    const before = readTree(appRoot);
    const refused = spawnSync(ruby, ["-I", join(root, "lib"), join(root, "scripts", "rails", "app.rb"), "--output", appRoot], {
      cwd: root,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    if (refused.status === 0 || !refused.stderr.includes("Refusing to overwrite non-RailsHx-owned file") || !refused.stderr.includes("lib/tasks/hxruby.rake")) {
      process.stdout.write(refused.stdout);
      process.stderr.write(refused.stderr);
      fail("the install did not refuse a hand-written scaffold file");
    }
    const changed = changedFiles(before, readTree(appRoot));
    if (changed.length !== 0) {
      fail(`a refused install wrote files before it stopped: ${changed.join(", ")}`);
    }
  } finally {
    rmSync(appRoot, { force: true, recursive: true });
  }
}

function compileGeneratedStarter() {
  compileServerBuild(tempRoot);

  run("haxe", [
    "build-client.hxml",
  ], {
    cwd: tempRoot,
    env: { ...process.env, HXRUBY_GEM_ROOT: root },
  });
  run(ruby, [
    "-I",
    join(root, "lib"),
    "-e",
    "require 'hxruby/tasks'; HXRuby::Tasks.rewrite_importmap_module_imports('app/javascript/railshx', 'railshx')",
  ], { cwd: tempRoot });
  if (!existsSync(join(tempRoot, "app", "javascript", "railshx", "app.js"))) {
    fail("generated client build did not emit app/javascript/railshx/app.js");
  }
  if (!existsSync(join(tempRoot, "app", "javascript", "railshx", "client", "Boot.js"))) {
    fail("generated client build did not emit Genes module graph");
  }
  expectFile("app/javascript/railshx/app.js", [
    'from "railshx/genes/Register"',
    'from "railshx/client/Boot"',
  ]);
  expectFile("app/javascript/railshx/client/Boot.js", [
    "static async readySoon",
    "await Async.delay(50)",
    'data-railshx-client"',
  ]);
  // The flag text above proved nothing on its own: `-D source-map` compiled
  // and wrote no map (haxe_ruby-5ef1.14). Check the emitted files, after the
  // importmap rewrite, as Rails will serve them.
  const sourceMapFailures = [
    ...sourceMapProblems(join(tempRoot, "app", "javascript", "railshx", "app.js"), { haxeSource: "app_haxe/client/Boot.hx", embedsSources: true }),
    ...sourceMapProblems(join(tempRoot, "app", "javascript", "railshx", "client", "Boot.js"), { haxeSource: "app_haxe/client/Boot.hx", embedsSources: true }),
  ];
  if (sourceMapFailures.length > 0) {
    fail(`generated client build did not write usable source maps:\n  ${sourceMapFailures.join("\n  ")}`);
  }
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

// Resolve the concrete interpreter while the repository's Ruby version file is
// still in scope. Version managers can otherwise select a different Ruby after
// this test changes into its generated application under the system temp path.
function resolveRuby() {
  const result = spawnSync("ruby", ["-rrbconfig", "-e", "print RbConfig.ruby"], {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  const executable = result.stdout.trim();
  if (result.status !== 0 || executable.length === 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail("could not resolve the repository-selected Ruby interpreter");
  }
  return executable;
}

function fail(message) {
  console.error(`[rails-app-generator] ERROR: ${message}`);
  process.exit(1);
}

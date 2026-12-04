#!/usr/bin/env node

const { appendFileSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { tmpdir } = require("node:os");
const { spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const tempRoot = mkdtempSync(join(tmpdir(), "railshx-app."));
const ruby = resolveRuby();

try {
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
    "-main Boot",
  ]);
  expectFile("app_haxe/Boot.hx", [
    "class Boot",
    "import controllers.HomeController;",
    "import routes.AppRoutes;",
    "import views.ApplicationLayoutView;",
    "import views.HomeIndexView;",
  ]);
  expectFile("app_haxe/controllers/HomeController.hx", [
    "package controllers;",
    "@:railsController",
    "class HomeController extends rails.action_controller.Base",
    "ViewMacro.renderTemplateWithLayout",
    "Template.layout(ApplicationLayoutView)",
  ]);
  expectFile("app_haxe/views/ApplicationLayoutView.hx", [
    "package views;",
    '@:railsTemplate("layouts/application")',
    '@:railsTemplateAst("render")',
    "<csrf_meta_tags />",
    "<rails_yield />",
  ]);
  expectFile("app_haxe/views/HomeIndexView.hx", [
    "package views;",
    '@:railsTemplate("controllers/home/index")',
    '@:railsTemplateAst("render")',
    "${locals.appName}",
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
    "-D source-map",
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
    "bin/rails generate hxruby:scaffold Message body:String --controller --hotwire",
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
    "generated Ruby or ERB path and line",
    "Browser source maps are not emitted today",
    // This run uses a custom output root, which selects the legacy layout.
    "generated Ruby in `engines/blog/app/haxe_gen/**`",
    "## Reading A Compile Error",
    "app_haxe/controllers/HomeController.hx:12: characters 5-20 : message",
    "Ignore a trailing `Build failure` line",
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
  expectFileOmits("AGENTS.md", ["Browser builds use Haxe source maps"]);
  expectFile("CLAUDE.md", [
    "@AGENTS.md",
    "## Claude Code notes",
    "bundle exec rake hxruby:check",
  ]);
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
    ["haxe_libraries/railshx.client.hxml", "haxe_dependency", "hxruby:install"],
    ["haxe_libraries/genes.hxml", "haxe_dependency", "hxruby:install"],
    ["haxe_libraries/helder.set.hxml", "haxe_dependency", "hxruby:install"],
    ["docs/railshx/gem_layers.md", "docs", "hxruby:install"],
    ["docs/railshx/hotwire.md", "docs", "hxruby:install"],
    ["config/importmap.rb", "rails_config", "hxruby:install"],
    ["bin/railshx-dev", "bin_script", "hxruby:install"],
    ["AGENTS.md", "app_scaffold", "hxruby:install"],
    ["CLAUDE.md", "app_scaffold", "hxruby:install"],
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

  expectClaudeFileProtection();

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
  for (const required of ["build.hxml", ".haxerc", "AGENTS.md", "CLAUDE.md", "haxe_libraries/genes.hxml", "app_haxe/Boot.hx", "app_haxe/client/Boot.hx", "app_haxe/routes/Routes.hx"]) {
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

  // Overwrite protection for an edited scaffold is unchanged.
  const rerun = spawnSync(ruby, ["-I", join(root, "lib"), join(root, "scripts", "rails", "app.rb"), "--output", tempRoot, "--name", "TypedTasks", "--source", "app_haxe", "--main", "Boot", "--rails-output-root", "engines/blog/app/haxe_gen"], {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (rerun.status === 0 || !rerun.stderr.includes("Refusing to overwrite modified RailsHx output") || readFileSync(editedSource, "utf8") !== editedContent) {
    fail("the install generator did not protect an edited scaffold after hxruby:clean");
  }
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

// CLAUDE.md is the user's own agent configuration. The generator must keep a
// hand-written file (even with --force) and a generated file that the user has
// changed, and the rest of the install must still complete.
function expectClaudeFileProtection() {
  const claudeRoot = mkdtempSync(join(tmpdir(), "railshx-app-claude."));
  const claudePath = join(claudeRoot, "CLAUDE.md");
  const generate = (extraArgs = []) => run(ruby, [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "app.rb"),
    "--output",
    claudeRoot,
    ...extraArgs,
  ]);
  try {
    const userContent = "# My own Claude notes\n";
    writeFileSync(claudePath, userContent);
    for (const extraArgs of [[], ["--force"]]) {
      const result = generate(extraArgs);
      if (readFileSync(claudePath, "utf8") !== userContent) {
        fail(`rails app generator overwrote a user CLAUDE.md (args: ${extraArgs.join(" ") || "none"})`);
      }
      if (!result.stdout.includes("Kept the existing CLAUDE.md")) {
        fail("rails app generator did not report the kept CLAUDE.md");
      }
    }
    const manifest = JSON.parse(readFileSync(join(claudeRoot, ".railshx", "manifest.json"), "utf8"));
    if (manifest.outputs.some((entry) => entry.output === "CLAUDE.md")) {
      fail("rails app generator recorded a user CLAUDE.md as RailsHx-owned");
    }
    // The default layout is Rails-native, so the guidance must not name the
    // legacy output root.
    const agents = readFileSync(join(claudeRoot, "AGENTS.md"), "utf8");
    if (!agents.includes("app/lib/railshx/generated/**") || agents.includes("app/haxe_gen")) {
      fail("default-layout AGENTS.md does not describe the Rails-native generated paths");
    }

    rmSync(claudePath);
    generate();
    const note = "\n- A note that the user added.\n";
    appendFileSync(claudePath, note);
    generate();
    const edited = readFileSync(claudePath, "utf8");
    if (!edited.startsWith("@AGENTS.md") || !edited.endsWith(note)) {
      fail("rails app generator replaced a generated CLAUDE.md that the user had changed");
    }
  } finally {
    rmSync(claudeRoot, { force: true, recursive: true });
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

function compileGeneratedStarter() {
  const original = readFileSync(join(tempRoot, "build.hxml"), "utf8");
  const localBuild = original
    .split(/\r?\n/)
    .filter((line) => line !== "-lib reflaxe.ruby")
    .join("\n");
  writeFileSync(join(tempRoot, "build.local.hxml"), `${localBuild}\n`);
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
  ], { cwd: tempRoot });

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

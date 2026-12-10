#!/usr/bin/env node

"use strict";

/**
 * Warm compile-server parity: a compile through `haxe --wait` must write the
 * same output tree as a fresh compile of the same sources.
 *
 * Why: the Haxe compile server keeps typed modules between compiles, and
 * Reflaxe's build cache check then gives the generator only the classes that
 * were typed again. The Ruby output has files that depend on every type
 * (`hx_loader.rb`, `run.rb`, the runtime file set, `.railshx/manifest.json`,
 * `_GeneratedFiles.json`), so a partial generation dropped requires and kept
 * the files of deleted types (review finding PERF-4 / SIB-4). The compiler
 * now turns that filter off (`RubyCompileServerPolicy`). Snapshots and smokes
 * start a new compiler process for each compile, so they cannot see this.
 *
 * What it does: each scenario has its own `haxe --wait` server and copies a
 * fixture. For each step it edits the copy, compiles it through the server
 * into one long-lived output directory, compiles it without the server into
 * an empty directory, and compares the two trees byte for byte. The only
 * field that may differ is the build counter `id` in `_GeneratedFiles.json`.
 * Steps with `run` also execute the warm output, and Rails scenarios check
 * the ownership manifest against the disk.
 *
 * A compile that reports success without an output tree stops the run with
 * its own message: `haxe --connect` exits with 0 when its server goes away in
 * the middle of a compile. Work files go to
 * `test/.generated/warm_server_parity/run-<pid>`, so two runs in one checkout
 * do not delete each other's trees.
 *
 * It also runs a negative control (the gate must see the difference when the
 * partial generation is back) and rejects `@:persistent` in compiler code.
 *
 * Scenarios:
 * - pure:   add, rename and delete a class; edit a method body; add and
 *           remove a static-initializer dependency; add and delete an enum.
 * - rails:  add and delete an `@:railsTemplate` view, a controller and a
 *           model; edit a controller body; reference a Rails-owned ERB
 *           partial through `Template.existing` and `StreamTarget.existing`,
 *           then remove its target id and delete it. Those steps set
 *           `expectError`: the warm compile must fail like the fresh one,
 *           which needs the file dependency that `RailsViewRoots` registers.
 * - cli:    `examples/rubyhx_cli`, the example where a body edit dropped
 *           about 50 requires from the loader.
 * - todoapp: `examples/todoapp_rails`; edit a controller body, add and
 *           delete a view.
 *
 * Options:
 *   --define NAME      extra define for every compile (repeatable). With
 *                      `reflaxe_ruby_unsafe_partial_server_generation` the gate
 *                      shows the failures it exists to catch.
 *   --only NAME        run one scenario.
 *   --keep-going       report every failing step instead of the first.
 *   --timings          print the duration of each compile.
 */

const { spawn } = require("node:child_process");
const { createHash } = require("node:crypto");
const { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, utimesSync, writeFileSync } = require("node:fs");
const net = require("node:net");
const { dirname, join, relative, resolve } = require("node:path");
const { killProcessGroup, reflaxeCandidates, spawnBounded, spawnSyncBounded } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureRoot = join(root, "test", "warm_server_parity");
const workBase = join(root, "test", ".generated", "warm_server_parity");
// Each run has its own directory. A second run in the same checkout used to
// delete the shared directory while the first run was reading it.
const workRoot = join(workBase, `run-${process.pid}`);
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));

const args = process.argv.slice(2);
// Keep in step with RubyCompileServerPolicy.UNSAFE_PARTIAL_GENERATION_DEFINE.
const unsafePartialGenerationDefine = "reflaxe_ruby_unsafe_partial_server_generation";
const extraDefines = [];
let only = null;
let keepGoing = false;
let timings = false;
for (let index = 0; index < args.length; index += 1) {
  const arg = args[index];
  if (arg === "--define") {
    extraDefines.push(args[++index]);
  } else if (arg === "--only") {
    only = args[++index];
  } else if (arg === "--keep-going") {
    keepGoing = true;
  } else if (arg === "--timings") {
    timings = true;
  } else {
    console.error(`[warm-server-parity] unknown option ${arg}`);
    process.exit(2);
  }
}

// Each step edits the source copy through `edit`, which has `write`, `remove`
// and `replace`. `run` gives arguments for `ruby run.rb` and the expected
// standard output of the warm build. `expectError` is a pattern that both the
// warm and the fresh compile must fail with; no trees are compared then.
const pureMain = (body) => `class Main {\n\tstatic function main():Void {\n${body.map((line) => `\t\t${line}\n`).join("")}\t}\n}\n`;
const baseBody = ['Sys.println(Greeter.greet("warm"));', "Sys.println(Registry.describe());"];
// A Rails-owned ERB partial inside the source copy (a view root between the
// source files and the working directory) and the class that checks it.
const legacyBadgePath = "app/views/legacy/_badge.html.erb";
const legacyBadgeErb = '<span id="legacy-badge"><%= label %></span>\n';
const legacyRefsSource = [
  "import rails.action_view.Template;",
  "import rails.turbo.StreamTarget;",
  "",
  "typedef LegacyBadgeLocals = {",
  "\tvar label:String;",
  "}",
  "",
  "class LegacyRefs {",
  "\tpublic static function describe():String {",
  '\t\tvar badge:Template<LegacyBadgeLocals> = Template.existing("legacy/badge");',
  '\t\tvar target:StreamTarget = StreamTarget.existing("legacy/badge", "legacy-badge");',
  '\t\treturn badge.templatePath + " " + target;',
  "\t}",
  "}",
  "",
].join("\n");
const scenarios = [
  {
    name: "pure",
    fixture: join(fixtureRoot, "pure"),
    steps: [
      { label: "first compile", edit: () => {}, run: { stdout: "hello warm\nbase\n" } },
      {
        label: "add a class",
        edit: (src) => {
          src.write("Extra.hx", "class Extra {\n\tpublic static function label():String {\n\t\treturn \"extra\";\n\t}\n}\n");
          src.write("Main.hx", pureMain([...baseBody, "Sys.println(Extra.label());"]));
        },
        run: { stdout: "hello warm\nbase\nextra\n" },
      },
      {
        label: "edit a method body",
        edit: (src) => src.replace("Greeter.hx", '"hello " + name', '"hi " + name.toUpperCase()'),
        run: { stdout: "hi WARM\nbase\nextra\n" },
      },
      {
        label: "rename a class",
        edit: (src) => {
          src.remove("Extra.hx");
          src.write("Renamed.hx", "class Renamed {\n\tpublic static function label():String {\n\t\treturn \"renamed\";\n\t}\n}\n");
          src.write("Main.hx", pureMain([...baseBody, "Sys.println(Renamed.label());"]));
        },
        run: { stdout: "hi WARM\nbase\nrenamed\n" },
      },
      {
        label: "add a static-initializer dependency",
        edit: (src) => {
          src.write("Defaults.hx", "class Defaults {\n\tpublic static var names:Array<String> = [\"alpha\", \"beta\"];\n}\n");
          src.replace("Registry.hx", '["base"]', 'Defaults.names.concat(["base"])');
        },
        run: { stdout: "hi WARM\nalpha,beta,base\nrenamed\n" },
      },
      {
        label: "remove the static-initializer dependency",
        edit: (src) => {
          src.remove("Defaults.hx");
          src.replace("Registry.hx", 'Defaults.names.concat(["base"])', '["base"]');
        },
        run: { stdout: "hi WARM\nbase\nrenamed\n" },
      },
      {
        label: "add an enum",
        edit: (src) => {
          src.write("Mood.hx", "enum Mood {\n\tCalm;\n\tLoud(level:Int);\n}\n");
          src.write("Main.hx", pureMain([...baseBody, "Sys.println(Renamed.label());", "Sys.println(Std.string(Mood.Loud(3)));"]));
        },
        run: { stdout: "hi WARM\nbase\nrenamed\nLoud(3)\n" },
      },
      {
        label: "delete a class and an enum",
        edit: (src) => {
          src.remove("Renamed.hx");
          src.remove("Mood.hx");
          src.write("Main.hx", pureMain(baseBody));
        },
        run: { stdout: "hi WARM\nbase\n" },
      },
    ],
  },
  {
    name: "rails",
    fixture: join(fixtureRoot, "rails"),
    rails: true,
    defines: ["reflaxe_ruby_strict_examples", "reflaxe_ruby_rails"],
    steps: [
      { label: "first compile", edit: () => {} },
      {
        label: "add a view",
        edit: (src) => {
          src.write("views/BadgeView.hx", [
            "package views;",
            "",
            "import rails.action_view.HtmlNode;",
            "",
            "typedef BadgeLocals = {",
            "\tvar label:String;",
            "}",
            "",
            '@:railsTemplate("notes/_badge")',
            '@:railsTemplateAst("render")',
            "class BadgeView {",
            "\tpublic static function render(locals:BadgeLocals):HtmlNode {",
            '\t\treturn <span class="badge">${locals.label}</span>;',
            "\t}",
            "}",
            "",
          ].join("\n"));
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "views.NoteView", "views.BadgeView"]));
        },
        expectFiles: ["app/views/notes/_badge.html.erb"],
      },
      {
        label: "add a controller",
        edit: (src) => {
          src.write("controllers/TagsController.hx", "package controllers;\n\n@:railsController\nclass TagsController extends rails.action_controller.Base {\n\tstatic final lifecycle = [];\n\n\tpublic function index():Void {}\n}\n");
          src.write("Main.hx", railsMain(["controllers.NotesController", "controllers.TagsController", "models.Note", "views.NoteView", "views.BadgeView"]));
        },
        expectFiles: ["app/controllers/tags_controller.rb"],
      },
      {
        label: "add a model",
        edit: (src) => {
          src.write("models/Tag.hx", "package models;\n\n@:railsModel(\"tags\")\nclass Tag extends rails.active_record.Base<Tag> {\n\t@:railsColumn({primaryKey: true, dbType: \"bigint\"})\n\tpublic var id:Int;\n\n\t@:railsColumn\n\tpublic var name:String;\n}\n");
          src.write("Main.hx", railsMain(["controllers.NotesController", "controllers.TagsController", "models.Note", "models.Tag", "views.NoteView", "views.BadgeView"]));
        },
        expectFiles: ["app/models/tag.rb"],
      },
      {
        label: "edit a controller body",
        edit: (src) => src.replace("controllers/NotesController.hx", "public function index():Void {}", "public function index():Void {\n\t\tvar count = 1 + 2;\n\t\tSys.println(count);\n\t}"),
      },
      {
        label: "delete a view",
        edit: (src) => {
          src.remove("views/BadgeView.hx");
          src.write("Main.hx", railsMain(["controllers.NotesController", "controllers.TagsController", "models.Note", "models.Tag", "views.NoteView"]));
        },
        expectNoFiles: ["app/views/notes/_badge.html.erb"],
      },
      {
        label: "delete a controller",
        edit: (src) => {
          src.remove("controllers/TagsController.hx");
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "models.Tag", "views.NoteView"]));
        },
        expectNoFiles: ["app/controllers/tags_controller.rb"],
      },
      {
        label: "delete a model",
        edit: (src) => {
          src.remove("models/Tag.hx");
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "views.NoteView"]));
        },
        expectNoFiles: ["app/models/tag.rb"],
      },
      // A Rails-owned ERB file is not a Haxe source, so only the dependency
      // that `rails.macros.RailsViewRoots` registers makes the server type
      // the referencing module again when the file changes.
      {
        label: "reference a Rails-owned ERB partial",
        edit: (src) => {
          src.write(legacyBadgePath, legacyBadgeErb);
          src.write("LegacyRefs.hx", legacyRefsSource);
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "views.NoteView", "LegacyRefs"]));
        },
      },
      {
        label: "remove the stream target id from the ERB partial",
        edit: (src) => src.replace(legacyBadgePath, 'id="legacy-badge"', 'id="legacy-badge-renamed"'),
        expectError: /StreamTarget\.existing could not find static id="legacy-badge" in Rails ERB template "legacy\/badge"/,
      },
      {
        label: "delete the ERB partial",
        edit: (src) => src.remove(legacyBadgePath),
        expectError: /Template\.existing could not find a Rails ERB template for `legacy\/badge`/,
      },
      {
        label: "restore the ERB partial",
        edit: (src) => src.write(legacyBadgePath, legacyBadgeErb),
      },
    ],
  },
  {
    name: "cli",
    fixture: join(root, "examples", "rubyhx_cli"),
    skip: ["out", "README.md", "build.hxml"],
    steps: [
      { label: "first compile", edit: () => {}, run: { args: ["__missing__.txt"], status: 66 } },
      {
        // The review reproduced the dropped requires with exactly this kind of edit.
        label: "edit a method body",
        edit: (src) => src.replace("ReportCli.hx", '"Usage: rubyhx-report PATH"', '"Usage: rubyhx-report FILE"'),
        run: { args: ["__missing__.txt"], status: 66 },
      },
      {
        label: "edit a second file",
        edit: (src) => src.replace("Main.hx", "ReportCli.execute(Sys.args());", "var cliArgs = Sys.args();\n\t\tReportCli.execute(cliArgs);"),
        run: { args: ["__missing__.txt"], status: 66 },
      },
    ],
  },
  {
    // The dogfood app: the largest Rails graph in the repository, compiled the
    // way `npm run todoapp:compile` compiles it.
    name: "todoapp",
    fixture: join(root, "examples", "todoapp_rails", "src"),
    skip: ["e2e", "assets"],
    rails: true,
    defines: ["reflaxe_ruby_rails"],
    steps: [
      { label: "first compile", edit: () => {} },
      {
        label: "edit a controller body",
        edit: (src) => src.replace("controllers/TodosController.hx", "var currentUser = UserAuth.currentRequired(this);\n\t\tvar titles", "var currentUser = UserAuth.currentRequired(this);\n\t\tvar warmProbe = currentUser.id;\n\t\tSys.println(warmProbe);\n\t\tvar titles"),
      },
      {
        label: "add a view",
        edit: (src) => {
          src.write("views/WarmProbeView.hx", [
            "package views;",
            "",
            "import rails.action_view.HtmlNode;",
            "",
            "typedef WarmProbeLocals = {",
            "\tvar label:String;",
            "}",
            "",
            '@:railsTemplate("todos/_warm_probe")',
            '@:railsTemplateAst("render")',
            "class WarmProbeView {",
            "\tpublic static function render(locals:WarmProbeLocals):HtmlNode {",
            '\t\treturn <span class="probe">${locals.label}</span>;',
            "\t}",
            "}",
            "",
          ].join("\n"));
          src.replace("Main.hx", "import views.UserManagementView;\n", "import views.UserManagementView;\nimport views.WarmProbeView;\n");
          src.replace("Main.hx", "static function main() {\n", "static function main() {\n\t\tvar warmProbe:Class<WarmProbeView> = null;\n");
        },
        expectFiles: ["app/views/todos/_warm_probe.html.erb"],
      },
      {
        label: "delete the view",
        edit: (src) => {
          src.remove("views/WarmProbeView.hx");
          src.replace("Main.hx", "import views.WarmProbeView;\n", "");
          src.replace("Main.hx", "\t\tvar warmProbe:Class<WarmProbeView> = null;\n", "");
        },
        expectNoFiles: ["app/views/todos/_warm_probe.html.erb"],
      },
    ],
  },
];

function railsMain(types) {
  const names = types.map((type) => type.split(".").pop());
  return [
    ...types.map((type) => `import ${type};`),
    "",
    "class Main {",
    "\tstatic function main():Void {",
    // A view class compiles to ERB and has no Ruby constant, so its reference is typed only.
    ...names.map((name, index) => `\t\tvar ref${index}:Class<${name}> = ${name.endsWith("View") ? "null" : name};`),
    `\t\tSys.println(${names.map((_name, index) => `ref${index} != null`).join(" && ")});`,
    "\t}",
    "}",
    "",
  ].join("\n");
}

let failures = 0;
const servers = new Set();
// Source edits get strictly increasing modification times. The server compares
// file times, and two edits inside one clock tick must not look like one.
let editClock = Math.floor(Date.now() / 1000) - 3600;

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    stopServers();
    process.exit(1);
  });
}

main().then(
  () => {
    stopServers();
    if (failures > 0) {
      console.error(`[warm-server-parity] FAILED: ${failures} check(s) failed.`);
      process.exit(1);
    }
    console.log("[warm-server-parity] OK");
  },
  (error) => {
    stopServers();
    console.error(error instanceof Error ? error.stack : error);
    process.exit(1);
  },
);

async function main() {
  if (!reflaxeSrc) {
    throw new Error("Unable to find vendored Reflaxe source for the warm server parity gate.");
  }
  removeFinishedRuns();
  mkdirSync(workRoot, { recursive: true });
  checkNoPersistentState();

  const selected = scenarios.filter((scenario) => only == null || scenario.name === only);
  if (selected.length === 0) {
    throw new Error(`No scenario is named ${only}.`);
  }
  // Each scenario has its own server, because a server that alternates between
  // projects types everything again and so hides the defect. The scenarios run
  // at the same time to keep the gate short.
  const runs = selected.map((scenario) => runScenario(scenario, { defines: extraDefines, work: join(workRoot, scenario.name), report: true }));
  if (only == null && extraDefines.length === 0) {
    runs.push(negativeControl());
  }
  for (const differing of await Promise.all(runs)) {
    failures += differing;
  }
}

// Removes what earlier runs left behind. The directory of a run that is still
// alive stays, because that run reads it. Entries that are not `run-<pid>`
// come from the layout before runs had their own directory.
function removeFinishedRuns() {
  if (!existsSync(workBase)) return;
  for (const name of readdirSync(workBase)) {
    const match = /^run-(\d+)$/.exec(name);
    if (match && Number(match[1]) !== process.pid && processIsAlive(Number(match[1]))) continue;
    rmSync(join(workBase, name), { force: true, recursive: true });
  }
}

function processIsAlive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    return error != null && error.code === "EPERM";
  }
}

// The gate must be able to fail. With Reflaxe's partial generation kept, the
// body edit in the CLI example has to differ from a fresh compile; if it does
// not, the server no longer reuses modules here and the gate proves nothing.
async function negativeControl() {
  const scenario = scenarios.find((candidate) => candidate.name === "cli");
  const differing = await runScenario(scenario, { defines: [unsafePartialGenerationDefine], work: join(workRoot, "negative_control"), report: false });
  if (differing === 0) {
    console.error(`[warm-server-parity] negative control: -D ${unsafePartialGenerationDefine} did not change the warm output, so this gate cannot see a partial generation.`);
    return 1;
  }
  console.log(`[warm-server-parity] negative control: partial generation differs from a fresh compile in ${differing} step(s), as expected`);
  return 0;
}

// Haxe initializes the static variables of macro code again for each compile,
// so compiler state cannot leak from one compile to the next. `@:persistent`
// is the one way to opt out of that; the compiler has no use for it.
function checkNoPersistentState() {
  const offenders = [];
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const path = join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(path);
      } else if (entry.name.endsWith(".hx")) {
        const lines = readFileSync(path, "utf8").split("\n");
        lines.forEach((line, index) => {
          if (/@:persistent\b/.test(line) && !/^\s*(\/\/|\*|\/\*)/.test(line) && !line.includes("`@:persistent`")) {
            offenders.push(`${relative(root, path)}:${index + 1}`);
          }
        });
      }
    }
  };
  walk(join(root, "src"));
  walk(join(root, "std"));
  if (offenders.length > 0) {
    failures += 1;
    console.error(`[warm-server-parity] @:persistent keeps a static variable across compiles of one server. Compiler state must start empty for each compile:\n  ${offenders.join("\n  ")}`);
  }
}

// Returns the number of steps whose warm output differs from a fresh compile.
async function runScenario(scenario, { defines, work, report }) {
  const src = join(work, "src");
  const warmOut = join(work, "warm");
  const fixtureSkips = scenario.skip ?? [];
  cpSync(scenario.fixture, src, { recursive: true, filter: (path) => !fixtureSkips.includes(relative(scenario.fixture, path)) });
  touchTree(src);
  const editor = sourceEditor(src);
  const { server, port } = await startOwnServer();
  let differing = 0;

  try {
    for (const [index, step] of scenario.steps.entries()) {
      const label = `${scenario.name} ${index}: ${step.label}`;
      step.edit(editor);
      const coldOut = join(work, `cold_${index}`);
      const [warm, cold] = await Promise.all([
        compile(scenario, src, warmOut, ["--connect", String(port)], defines),
        compile(scenario, src, coldOut, [], defines),
      ]);
      if (timings && report) {
        console.log(`[warm-server-parity] ${label}: warm ${warm.ms}ms, fresh ${cold.ms}ms`);
      }
      if (step.expectError) {
        // Both compiles must stop with the same diagnostic. A warm compile
        // that passes here reused a module whose input file changed.
        if (cold.status === 0 || !step.expectError.test(`${cold.stdout}${cold.stderr}`)) {
          throw new Error(`${label}: the fresh compile did not fail with ${step.expectError}, so the step itself is wrong.\n${cold.stdout}${cold.stderr}`);
        }
        rmSync(coldOut, { force: true, recursive: true });
        if (warm.status !== 0 && step.expectError.test(`${warm.stdout}${warm.stderr}`)) {
          if (report) console.log(`[warm-server-parity] ${label}: fails like a fresh compile`);
          continue;
        }
        differing += 1;
        if (report) {
          const outcome = warm.status === 0 ? "passed" : `failed differently:\n${warm.stdout}${warm.stderr}`;
          console.error(`[warm-server-parity] ${label}: a fresh compile fails with ${step.expectError}, but the warm compile ${outcome}`);
        }
        if (!keepGoing) return differing;
        continue;
      }
      if (cold.status !== 0) {
        throw new Error(`${label}: the fresh compile failed, so the step itself is wrong.\n${cold.stdout}${cold.stderr}`);
      }
      requireOutputRoot(`${label}: the fresh compile`, coldOut, cold);
      const problems = [];
      if (warm.status !== 0) {
        problems.push(`the warm compile failed:\n${warm.stdout}${warm.stderr}`);
      } else {
        // `haxe --connect` exits with 0 when the server closes the connection
        // before it sends a result, for example when the server is killed in
        // the middle of the compile. That is a broken run, not a parity
        // difference, so it must not count as one (the negative control
        // expects a difference).
        requireOutputRoot(`${label}: the warm compile through port ${port} (${describeServer(server)})`, warmOut, warm);
        problems.push(...compareTrees(warmOut, coldOut));
        for (const path of step.expectFiles ?? []) {
          if (!existsSync(join(warmOut, path))) problems.push(`missing ${path}`);
        }
        for (const path of step.expectNoFiles ?? []) {
          if (existsSync(join(warmOut, path))) problems.push(`stale ${path}`);
        }
        if (scenario.rails) {
          problems.push(...manifestProblems(warmOut));
        }
        if (step.run && problems.length === 0) {
          problems.push(...runProblems(warmOut, step.run));
        }
      }
      if (problems.length > 0) {
        differing += 1;
        if (report) {
          console.error(`[warm-server-parity] ${label}: warm output differs from a fresh compile:`);
          for (const problem of problems.slice(0, 20)) {
            console.error(`  - ${problem.split("\n").join("\n    ")}`);
          }
          if (problems.length > 20) {
            console.error(`  - ... and ${problems.length - 20} more`);
          }
        }
        if (!keepGoing) {
          return differing;
        }
        // Continue from the fresh output so that one failure does not hide the next step.
        rmSync(warmOut, { force: true, recursive: true });
        cpSync(coldOut, warmOut, { recursive: true });
      } else if (report) {
        console.log(`[warm-server-parity] ${label}: same as a fresh compile`);
      }
      rmSync(coldOut, { force: true, recursive: true });
    }
  } finally {
    stopServer(server);
  }
  return differing;
}

// Stops the run when a compile that reported success left no output tree.
function requireOutputRoot(what, out, result) {
  if (existsSync(join(out, "_GeneratedFiles.json"))) return;
  const state = existsSync(out) ? "has no _GeneratedFiles.json" : "does not exist";
  throw new Error(
    `${what} exited with ${result.status}, but its output root ${out} ${state}. ` +
      `The compile did not run to the end; no trees were compared.\n${result.stdout}${result.stderr}`,
  );
}

function describeServer(server) {
  if (server.exitCode != null) return `server process ${server.pid} exited with ${server.exitCode}`;
  if (server.signalCode != null) return `server process ${server.pid} was stopped by ${server.signalCode}`;
  return `server process ${server.pid} is running`;
}

async function compile(scenario, src, out, serverArgs, defines) {
  const started = Date.now();
  const result = await spawnBounded("haxe", [
    ...serverArgs,
    "-D",
    `ruby_output=${out}`,
    "-D",
    "reflaxe_runtime",
    ...[...(scenario.defines ?? []), ...defines].flatMap((define) => ["-D", define]),
    "-cp",
    join(root, "src"),
    "-cp",
    src,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ], { cwd: root });
  return { ...result, ms: Date.now() - started };
}

// Byte comparison of two output trees. Returns one line for each difference.
function compareTrees(warmOut, coldOut) {
  const warm = readTree(warmOut);
  const cold = readTree(coldOut);
  const problems = [];
  for (const path of [...new Set([...warm.keys(), ...cold.keys()])].sort()) {
    if (!cold.has(path)) {
      problems.push(`stale file: ${path} (a fresh compile does not write it)`);
    } else if (!warm.has(path)) {
      problems.push(`missing file: ${path}`);
    } else if (!warm.get(path).equals(cold.get(path))) {
      problems.push(`different content: ${path}${firstDifference(warm.get(path), cold.get(path))}`);
    }
  }
  return problems;
}

function readTree(dir) {
  const files = new Map();
  const walk = (current) => {
    for (const name of readdirSync(current).sort()) {
      const path = join(current, name);
      if (statSync(path).isDirectory()) {
        walk(path);
      } else {
        const rel = relative(dir, path);
        files.set(rel, rel === "_GeneratedFiles.json" ? normalizedFileList(path) : readFileSync(path));
      }
    }
  };
  walk(dir);
  return files;
}

// Reflaxe counts builds of one output directory in `id`. The warm directory
// lives across steps and the fresh one does not, so the counter differs.
function normalizedFileList(path) {
  const data = JSON.parse(readFileSync(path, "utf8"));
  data.id = 0;
  data.filesGenerated = [...data.filesGenerated].sort();
  return Buffer.from(JSON.stringify(data, null, 2));
}

function firstDifference(warm, cold) {
  const warmLines = warm.toString("utf8").split("\n");
  const coldLines = cold.toString("utf8").split("\n");
  for (let index = 0; index < Math.max(warmLines.length, coldLines.length); index += 1) {
    if (warmLines[index] !== coldLines[index]) {
      return `\nline ${index + 1}\n  warm:  ${JSON.stringify(warmLines[index])}\n  fresh: ${JSON.stringify(coldLines[index])}\n(${warmLines.length} warm lines, ${coldLines.length} fresh lines)`;
    }
  }
  return "";
}

// The ownership manifest must list exactly the files on disk that the compile
// wrote, with the checksum of their bytes.
function manifestProblems(out) {
  const manifestPath = join(out, ".railshx", "manifest.json");
  if (!existsSync(manifestPath)) {
    return ["missing .railshx/manifest.json"];
  }
  const problems = [];
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  const recorded = new Map(manifest.outputs.map((entry) => [entry.output, entry]));
  const onDisk = [...readTree(out).keys()].filter((path) => path !== "_GeneratedFiles.json" && path !== join(".railshx", "manifest.json"));
  for (const path of onDisk) {
    const entry = recorded.get(path);
    if (!entry) {
      problems.push(`manifest does not record ${path}`);
    } else if (entry.sha256 !== createHash("sha256").update(readFileSync(join(out, path))).digest("hex")) {
      problems.push(`manifest checksum of ${path} does not match the file`);
    }
  }
  for (const path of recorded.keys()) {
    if (!onDisk.includes(path)) {
      problems.push(`manifest records ${path}, which is not on disk`);
    }
  }
  return problems;
}

function runProblems(out, expected) {
  const result = spawnSyncBounded("ruby", [join(out, "run.rb"), ...(expected.args ?? [])], { cwd: out, encoding: "utf8" });
  const problems = [];
  if (result.status !== (expected.status ?? 0)) {
    problems.push(`ruby run.rb exited with ${result.status}, expected ${expected.status ?? 0}:\n${result.stdout}${result.stderr}`);
  } else if (expected.stdout != null && result.stdout !== expected.stdout) {
    problems.push(`ruby run.rb printed ${JSON.stringify(result.stdout)}, expected ${JSON.stringify(expected.stdout)}`);
  }
  return problems;
}

function sourceEditor(src) {
  const stamp = (path) => {
    editClock += 2;
    utimesSync(path, editClock, editClock);
  };
  return {
    write(path, content) {
      mkdirSync(dirname(join(src, path)), { recursive: true });
      writeFileSync(join(src, path), content);
      stamp(join(src, path));
    },
    remove(path) {
      rmSync(join(src, path));
    },
    replace(path, from, to) {
      const before = readFileSync(join(src, path), "utf8");
      if (!before.includes(from)) {
        throw new Error(`${path} does not contain ${JSON.stringify(from)}; update the scenario.`);
      }
      writeFileSync(join(src, path), before.replace(from, to));
      stamp(join(src, path));
    },
  };
}

function touchTree(dir) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) {
      touchTree(path);
    } else {
      utimesSync(path, editClock, editClock);
    }
  }
}

function freePort() {
  return new Promise((resolvePromise, reject) => {
    const probe = net.createServer();
    probe.once("error", reject);
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => resolvePromise(port));
    });
  });
}

// Starts a server that this scenario owns. `freePort` closes its probe before
// `haxe --wait` binds the port, so another process can take the port in
// between. If that process is another compile server (a second gate on a
// shared machine), `canConnect` succeeds against it, and its owner stops it
// in the middle of our compile. A server that did not bind exits, so a start
// counts only when our own process is still alive after a short wait.
async function startOwnServer() {
  let lastError = null;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const port = await freePort();
    try {
      return { server: await startServer(port), port };
    } catch (error) {
      lastError = error;
    }
  }
  throw lastError;
}

// `haxe` can be the lix shim, a Node process that starts the real compiler, so
// the server gets its own process group and the whole group is stopped.
async function startServer(port) {
  if (await canConnect(port)) {
    throw new Error(`port ${port} already has a listener that is not our haxe --wait.`);
  }
  const server = spawn("haxe", ["--wait", String(port)], { cwd: root, detached: process.platform !== "win32", stdio: "ignore" });
  servers.add(server);
  let startError = null;
  server.on("error", (error) => {
    startError = error;
  });
  const deadline = Date.now() + 30000;
  const exited = () => server.exitCode != null || server.signalCode != null;
  while (Date.now() < deadline && startError == null && !exited()) {
    if (await canConnect(port)) {
      await new Promise((resolvePromise) => setTimeout(resolvePromise, 250));
      if (!exited() && startError == null) {
        return server;
      }
      break;
    }
    await new Promise((resolvePromise) => setTimeout(resolvePromise, 100));
  }
  stopServer(server);
  if (exited()) {
    throw new Error(`haxe --wait ${port} exited (${describeServer(server)}) before it served the port; another process owns that port.`);
  }
  throw new Error(startError ? `Unable to start haxe --wait: ${startError.message}` : `haxe --wait ${port} did not accept connections within 30s.`);
}

function canConnect(port) {
  return new Promise((resolvePromise) => {
    const socket = net.connect(port, "127.0.0.1");
    socket.once("connect", () => {
      socket.destroy();
      resolvePromise(true);
    });
    socket.once("error", () => resolvePromise(false));
  });
}

function stopServer(server) {
  if (servers.delete(server)) {
    killProcessGroup(server);
  }
}

function stopServers() {
  for (const server of [...servers]) {
    stopServer(server);
  }
}

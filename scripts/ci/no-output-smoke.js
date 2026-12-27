#!/usr/bin/env node
"use strict";

// `--no-output` must check everything and change no file.
//
// An editor starts with such a compile, and a CI job can use it as a check. Haxe
// still calls the generator then, so the compiler itself must not write.
//
// For each build, in one directory that holds the sources and the output:
// 1. Without earlier output, `--no-output` creates nothing.
// 2. After an ordinary compile, an edit changes a class, adds one and deletes
//    one. `--no-output` then changes no name, byte or time in the directory,
//    without a compile server and through one, and reports what the ordinary
//    compile reports.
// 3. An ordinary compile on the same server then writes the same files as a
//    fresh compile of the same sources.
// 4. An error of the check that runs last, before the files are written, stops
//    `--no-output` too.

const { createHash } = require("node:crypto");
const { cpSync, existsSync, lstatSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { spawnBounded } = require("./lib/haxe-compile");
const { startOwnServer, stopServers } = require("./lib/haxe-server");
const { compilerArgs, createStarterApp, starterServerArgs } = require("./lib/starter-app");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");
const work = join(root, "test", ".generated", "no_output", `run-${process.pid}`);
const deprecated = 'class Old {\n\t@:deprecated("Use another method")\n\tpublic static function run():Void {}\n}\n';

const builds = {
  // Plain Ruby output, with a stage report as another file that a compile writes.
  ruby: {
    out: "out",
    create: (directory) => {
      put(directory, "src/Main.hx", 'class Main {\n\tstatic function main():Void {\n\t\tGone.run();\n\t\tSys.println("first");\n\t}\n}\n');
      put(directory, "src/Gone.hx", "class Gone {\n\tpublic static function run():Void {}\n}\n");
    },
    args: () => ["-D", "ruby_output=out", "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_stage_times=stages.json", "-cp", "src", ...compilerArgs, "-main", "Main"],
    edit: (directory) => {
      put(directory, "src/Main.hx", 'class Main {\n\tstatic function main():Void {\n\t\tOld.run();\n\t\tSys.println("second");\n\t}\n}\n');
      put(directory, "src/Old.hx", deprecated);
      rmSync(join(directory, "src/Gone.hx"));
    },
    deleted: "out/gone.rb",
    added: "out/old.rb",
    warnings: ["Use another method"],
    // The stage report has times in it.
    varying: /^stages\.json$/,
    collision: { file: "src/Main.hx", from: "\t\tOld.run();", to: "\t\tOld.run();\n\t\tMine.run();", source: ["src/Mine.hx", "class Mine {\n\tpublic static function run():Void {}\n}\n"], output: "out/mine.rb", message: "RHX2038" },
  },
  todoapp: {
    out: "out",
    create: (directory) => cpSync(join(root, "examples", "todoapp_rails", "src"), join(directory, "src"), { recursive: true }),
    args: () => [
      ...["-D", "ruby_output=out", "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails", "-D", "railshx_strict_required_filters", "-cp", "src"],
      ...compilerArgs,
      ...todoappSourcesArgs("src"),
    ],
    edit: (directory) => {
      rmSync(join(directory, "src/previews/UserMailerPreview.hx"));
      put(directory, "src/shared/Old.hx", `package shared;\n\n${deprecated}\nclass UsesOld {\n\tpublic static function run():Void\n\t\tOld.run();\n}\n`);
      put(directory, "src/migrations/CreateNotes.hx", misspelledMigration("migrations"));
      change(directory, "src/controllers/TodosController.hx", "if (!todo.save()) {", "if (todo.save() == false) {");
    },
    deleted: "out/test/mailers/previews/user_mailer_preview.rb",
    added: "out/db/migrate/20260102000000_create_notes.rb",
    // One warning comes from Haxe, and one from the generator.
    warnings: ["Use another method", "RHX2013"],
    collision: { source: ["src/shared/Mine.hx", "package shared;\n\nclass Mine {\n\tpublic static function run():Void {}\n}\n"], output: "out/app/lib/railshx/generated/shared/mine.rb", message: "RHX2020" },
  },
  // The output directory is the app itself, with the sources in it.
  starter: {
    out: ".",
    create: createStarterApp,
    args: (directory) => starterServerArgs(directory),
    edit: (directory) => {
      put(directory, "src_haxe/migrations/CreateNotes.hx", misspelledMigration("migrations"));
      change(directory, "src_haxe/views/HomeIndexView.hx", "<h1>", "<h1 class=\"new\">");
      rmSync(join(directory, "src_haxe/models/Gone.hx"));
    },
    prepare: (directory) => put(directory, "src_haxe/models/Gone.hx", "package models;\n\nclass Gone {\n\tpublic static function run():Void {}\n}\n"),
    deleted: "app/lib/railshx/generated/models/gone.rb",
    added: "db/migrate/20260102000000_create_notes.rb",
    warnings: ["RHX2013"],
    collision: { source: ["src_haxe/models/Mine.hx", "package models;\n\nclass Mine {\n\tpublic static function run():Void {}\n}\n"], output: "app/lib/railshx/generated/models/mine.rb", message: "RHX2020" },
  },
};

// The table name is one letter away from a table that the file names.
function misspelledMigration(pack) {
  return [
    `package ${pack};`,
    "",
    "import rails.migration.Migration;",
    "import rails.migration.MigrationOperation;",
    "",
    '@:railsMigration({timestamp: "20260102000000", externalTables: ["people"]})',
    "class CreateNotes extends Migration {",
    '\tpublic static final operations:Array<MigrationOperation> = [AddColumn("peoplee", "note", StringColumn({nullable: true}))];',
    "}",
    "",
  ].join("\n");
}

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    cleanUp();
    process.exit(1);
  });
}

main().then(
  () => {
    cleanUp();
    console.log(`[no-output] OK: ${Object.keys(builds).join(", ")}`);
  },
  (error) => {
    cleanUp();
    console.error(error instanceof Error ? error.stack : error);
    process.exit(1);
  },
);

function cleanUp() {
  stopServers();
  rmSync(work, { force: true, recursive: true });
}

async function main() {
  for (const [name, build] of Object.entries(builds)) await runBuild(name, build);
}

async function runBuild(name, build) {
  const app = join(work, name);
  mkdirSync(app, { recursive: true });
  build.create(app);
  build.prepare?.(app);
  const { port } = await startOwnServer({ cwd: app });
  const cold = [];
  const server = ["--connect", String(port)];
  const run = (connect, more = []) => compile(app, [...connect, ...build.args(app), ...more]);

  const checkOnly = async (label, connect, expected) => {
    const before = treeOf(app);
    const result = await run(connect, ["--no-output"]);
    const changes = differences(before, treeOf(app));
    if (changes.length > 0) throw new Error(`${name}, ${label}: --no-output changed files:\n${changes.join("\n")}\n${result.text}`);
    if (expected === "success" && result.status !== 0) throw new Error(`${name}, ${label}: --no-output failed.\n${result.text}`);
    return result;
  };

  await checkOnly("no earlier output", cold, "success");
  await checkOnly("no earlier output, server", server, "success");
  succeed(name, await run(server));
  if (!existsSync(join(app, build.deleted))) throw new Error(`${name}: the first compile did not write ${build.deleted}.`);

  build.edit(app);
  const alone = await checkOnly("after an edit", cold, "success");
  const served = await checkOnly("after an edit, server", server, "success");
  const written = succeed(name, await run(server));
  for (const warning of build.warnings) {
    if (!written.text.includes(warning)) throw new Error(`${name}: the ordinary compile did not report "${warning}".\n${written.text}`);
  }
  for (const [label, result] of [["alone", alone], ["on a server", served]]) {
    if (messages(result) !== messages(written)) {
      throw new Error(`${name}: --no-output ${label} reports other messages than an ordinary compile.\n--no-output:\n${result.text}\nordinary:\n${written.text}`);
    }
  }
  if (existsSync(join(app, build.deleted)) || !existsSync(join(app, build.added))) {
    throw new Error(`${name}: the compile after --no-output did not delete ${build.deleted} or did not write ${build.added}.`);
  }

  // The same sources with no earlier output and no server.
  const fresh = join(work, `${name}_fresh`);
  mkdirSync(fresh, { recursive: true });
  build.create(fresh);
  build.prepare?.(fresh);
  build.edit(fresh);
  succeed(name, await compile(fresh, build.args(fresh)));
  // Reflaxe does not remove the empty directory of a deleted file.
  const contents = (directory) => new Map([...treeOf(directory)].filter(([path, { hash }]) => hash !== "directory" && !build.varying?.test(path)).map(([path, { hash }]) => [path, { hash }]));
  const unequal = differences(contents(fresh), contents(app));
  if (unequal.length > 0) throw new Error(`${name}: the compile after --no-output differs from a fresh compile:\n${unequal.join("\n")}`);

  // The ownership check runs when all files are printed.
  const { file, from, to, source, output, message } = build.collision;
  put(app, ...source);
  if (file != null) change(app, file, from, to);
  put(app, output, "# My own file\n");
  for (const [label, connect] of [["file in the way", cold], ["file in the way, server", server]]) {
    const result = await checkOnly(label, connect);
    const ordinary = await run(connect);
    if (result.status === 0 || !result.text.includes(message) || messages(result) !== messages(ordinary)) {
      throw new Error(`${name}, ${label}: expected the ${message} error of the ordinary compile.\n--no-output:\n${result.text}\nordinary:\n${ordinary.text}`);
    }
  }
}

async function compile(cwd, args) {
  const { status, stdout, stderr } = await spawnBounded("haxe", args, { cwd });
  return { status, text: `${stdout}${stderr}` };
}

function succeed(name, result) {
  if (result.status !== 0) throw new Error(`${name}: an ordinary compile failed.\n${result.text}`);
  return result;
}

// A partial rebuild prints the same messages in another order. The stage summary has times.
function messages({ text }) {
  return text.split("\n").filter((line) => line.trim() !== "" && line !== "No files updated." && !line.includes("[reflaxe-ruby-stage-times]")).sort().join("\n");
}

// Each file and directory with its time and, for a file, its bytes.
function treeOf(directory, prefix = "", tree = new Map()) {
  for (const entry of readdirSync(join(directory, prefix), { withFileTypes: true })) {
    const path = prefix === "" ? entry.name : `${prefix}/${entry.name}`;
    const time = String(lstatSync(join(directory, path), { bigint: true }).mtimeNs);
    tree.set(path, { time, hash: entry.isFile() ? hashOf(join(directory, path)) : entry.isDirectory() ? "directory" : "link" });
    if (entry.isDirectory()) treeOf(directory, path, tree);
  }
  if (prefix === "") tree.set(".", { time: String(lstatSync(directory, { bigint: true }).mtimeNs), hash: "directory" });
  return tree;
}

function hashOf(path) {
  const text = readFileSync(path);
  // Reflaxe counts the compiles of one output directory in this file.
  const bytes = path.endsWith("_GeneratedFiles.json") ? text.toString().replace(/"id":\s*\d+/, '"id": 0') : text;
  return createHash("sha256").update(bytes).digest("hex");
}

function differences(before, after) {
  const paths = new Set([...before.keys(), ...after.keys()]);
  return [...paths].sort().filter((path) => JSON.stringify(before.get(path)) !== JSON.stringify(after.get(path)))
    .map((path) => `${before.has(path) ? (after.has(path) ? "changed" : "deleted") : "added"}: ${path}`);
}

function put(directory, path, text) {
  mkdirSync(dirname(join(directory, path)), { recursive: true });
  writeFileSync(join(directory, path), text);
}

function change(directory, path, from, to) {
  const text = readFileSync(join(directory, path), "utf8");
  if (!text.includes(from)) throw new Error(`${path} does not contain ${from}.`);
  writeFileSync(join(directory, path), text.replace(from, to));
}

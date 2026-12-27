#!/usr/bin/env node
"use strict";

// `rake hxruby:models` in a Rails app: it compares the extern models of the Haxe
// code with the models of the running app. In the fixture, three contracts are
// right and two are wrong, and the exact report is the test.
//
// The snapshot test/snapshots/m1/rails_owned_models shows the list that the
// compiler writes for the task.

const { copyFileSync, mkdirSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { createApp, createLane, haxeArgs, railsAvailable, railsEnv, root } = require("./lib/small-rails-app");

const lane = createLane("rails-owned-models");
const fixture = join(root, "test", "fixtures", "rails_owned_models");
const app = lane.stage("compile and build the app", () => createApp(lane, {
  fixture,
  name: "rails_owned_models",
  requires: ["active_storage/engine"],
  config: "    config.active_storage.service = :test\n",
}));

const wrong = [
  "Book: the table is books, and Haxe has volumes",
  "Book.subtitle: the column can be NULL, and the Haxe type is not Null<...>",
  "Book.pages: the table has no such column",
  "Book.author: the association is optional, and the Haxe type is not Null<...>. Add {optional: true}",
  "Book.editor: the class is Author, and Haxe has Shelf",
  "Book.writer: the foreign_key is writer_id, and Haxe has editor_id",
  "Book.notes: the association is has_one, and Haxe has has_many",
  "Book.chapters: the model has no such association",
  "Ghost: the app has no such class",
];
const notes = [
  "note: Book: Haxe does not name these columns: id",
  "note: Book: Haxe does not name these associations: loans",
  "note: Note: Haxe does not name these columns: id",
  "note: Shelf: Haxe does not name these columns: id",
  "note: Shelf: Haxe does not name these associations: authors",
];

if (railsAvailable(lane, app)) {
  // An option and its value share a line in a build file.
  const compileFrom = (sources) => writeFileSync(join(app, "build.hxml"), `${haxeArgs(sources, app).join("\n").replace(/^(-\S+)\n/gm, "$1 ")}\n`);
  const check = (env = {}) => {
    const result = lane.run("bundle", ["exec", "rake", "hxruby:models"], { cwd: app, env: { ...railsEnv, ...env }, allowFailure: true });
    const lines = result.stdout.split("\n").filter((line) => line.startsWith("[hxruby:models] "));
    return { status: result.status, output: `${result.stdout}${result.stderr}`, report: lines.map((line) => line.slice(16)).join("\n") };
  };
  const expectReport = (found, status, expected) => {
    if (found.report !== expected || found.status !== status) lane.fail(`status ${found.status}\n${found.output}\nexpected status ${status} and\n${expected}`);
  };
  lane.stage("create the tables", () => lane.run("bundle", ["exec", "rails", "db:schema:load"], { cwd: app, env: railsEnv }));
  compileFrom(join(fixture, "src_haxe"));
  const report = [...notes, ...wrong, `${wrong.length} problems`].join("\n");
  lane.stage("report the wrong contracts", () => expectReport(check(), 0, report));
  lane.stage("fail with STRICT=1", () => expectReport(check({ STRICT: "1" }), 1, report));

  const sources = join(app, "tmp", "src_haxe");
  const main = (models) => {
    writeFileSync(join(sources, "Main.hx"), `@:rubyNoEmit class Main { static function main() { Sys.println([${models}].length); } }\n`);
  };
  mkdirSync(join(sources, "models"), { recursive: true });
  copyFileSync(join(fixture, "src_haxe", "models", "Shelf.hx"), join(sources, "models", "Shelf.hx"));
  compileFrom(sources);
  lane.stage("accept a right contract", () => {
    main("models.Shelf");
    expectReport(check({ STRICT: "1" }), 0, [...notes.slice(-2), "OK: Shelf"].join("\n"));
  });
  lane.stage("remove the list with the last contract", () => {
    main("1");
    expectReport(check({ STRICT: "1" }), 0, "OK: the Haxe code has no extern model");
  });
}

#!/usr/bin/env node
"use strict";

// Haxe positions for errors in generated Ruby and ERB, from the compile to the
// place where a person reads them.
//
//   1. The reader (runtime/hxruby/source_map.rb) with maps that this test writes.
//   2. A pure Ruby program raises in many ways. `haxe.CallStack`, the report of
//      an uncaught error and `rake hxruby:trace` name the marked Haxe lines.
//   3. The map is deterministic, a compile server writes the same one, and the
//      generated files are the same with and without it.
//   4. A Rails app raises in a controller, a model, a view, a partial, a job, a
//      mailer and a Haxe test. The error page, the log and `rails test` name the
//      Haxe lines. Production loads nothing of this.
//
// The Haxe sources hold the expected lines: `raise:NAME` is the line of the
// throw, `at:NAME` is a line of a caller, and `at:NAME:+2` is two lines below.

const { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, symlinkSync, utimesSync, writeFileSync } = require("node:fs");
const { join, relative } = require("node:path");
const { startOwnServer, stopServers } = require("./lib/haxe-server");
const { reflaxeCandidates } = require("./lib/haxe-compile");
const { createApp, createLane, haxeArgs: railsHaxeArgs, railsAvailable, railsEnv, root } = require("./lib/small-rails-app");

const lane = createLane("source-map");
const generated = join(root, "test", ".generated", "source_map");
const plainFixture = "test/fixtures/source_map";
const railsFixture = "test/fixtures/rails_source_map";
const RAILS_MAP = "tmp/hxruby/source_map.json";
const RUBY_MAP = "hxruby/source_map.json";

// `lane.fail` ends the process at once, so the server stops on every exit.
process.on("exit", stopServers);
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, () => process.exit(1));

main().catch((error) => lane.fail(error.stack ?? error));

async function main() {
  rmSync(generated, { force: true, recursive: true });
  mkdirSync(generated, { recursive: true });
  lane.stage("the reader and the trace command", () => lane.run("ruby", ["-W2", "-Ilib", "test/source_map_test.rb"]));
  const output = join(generated, "plain");
  lane.stage("pure Ruby: every kind of error", () => pureRuby(output));
  lane.stage("pure Ruby: only with the define", () => pureRubyWithoutMap(output));
  lane.stage("pure Ruby: below a namespace root", namespaceRoot);
  lane.stage("rake hxruby:trace", () => traceTask(output));
  lane.stage("Rails: the generated files and the map", railsFiles);
  await lane.stage("a compile server writes the same map", compileServer);
  railsApp();
}

function plainArgs(output, extra = []) {
  return [
    ...["-D", `ruby_output=${output}`, "-D", "reflaxe_runtime", "-cp", "src", "-cp", plainFixture, "-cp", reflaxeCandidates[0]],
    ...["--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()", "-main", "Main", ...extra],
  ];
}

function pureRuby(output) {
  lane.run("haxe", plainArgs(output, ["-D", "reflaxe_ruby_source_map"]));
  const marks = marksOf(plainFixture);
  const lines = lane.run("ruby", [join(output, "run.rb")]).stdout.trim().split("\n");
  const seen = lines.map((line) => line.split(" ")[0]);
  const expected = Object.keys(marks).map((mark) => mark.split(":")[1]).filter((name, index, all) => all.indexOf(name) === index && name !== "uncaught");
  same("the cases that ran", seen.slice().sort(), expected.sort());
  for (const line of lines) {
    const [name, ...places] = line.split(" ");
    // A library file has no place in Haxe, so its frame keeps the Ruby file.
    const haxe = places.filter((place) => place.startsWith(plainFixture));
    if (haxe[0] !== marks[`raise:${name}`]) lane.fail(`${name}: raised at ${marks[`raise:${name}`]}, reported ${haxe[0]}`);
    const caller = marks[`at:${name}`];
    if (caller && !haxe.includes(caller)) lane.fail(`${name}: ${caller} is not in the stack ${haxe.join(" ")}`);
    if (name === "library" && places[0].startsWith(plainFixture)) lane.fail("a library frame got a place in the application");
  }

  // Code that no Haxe line stands for has no position.
  const main = readFileSync(join(output, "main.rb"), "utf8").split("\n");
  const mapped = new Map(readMap(output, RUBY_MAP).files["main.rb"].lines.map((entry) => [entry[0], entry[1]]));
  main.forEach((text, index) => {
    if (/def self\.__hx_|^\s*#|require_relative|^class |attr_accessor/.test(text) && mapped.has(index + 1)) lane.fail(`main.rb:${index + 1} has a position: ${text}`);
  });

  const uncaught = lane.run("ruby", [join(output, "run.rb"), "uncaught"], { allowFailure: true });
  if (uncaught.status !== 1) lane.fail(`the uncaught error gave status ${uncaught.status}`);
  const report = uncaught.stderr.split("\n");
  same("the report of an uncaught error", report.slice(0, 3), [
    "Haxe positions of the error below:",
    `  ${marks["raise:method"]} (cases.rb:${rubyLine(output, "cases.rb", "raise HxException.new(text)")})`,
    `  ${marks["at:uncaught"]} (main.rb:${rubyLine(output, "main.rb", "cases.method_()")})`,
  ]);
  if (!uncaught.stderr.includes(`${join(output, "cases.rb")}:`)) lane.fail("the Ruby trace of the uncaught error is gone");
  // `Sys.exit` raises SystemExit in Ruby. That is no error, so nothing is printed.
  const exited = lane.run("ruby", [join(output, "run.rb"), "exit"], { allowFailure: true });
  if (exited.status !== 3 || exited.stderr !== "") lane.fail(`Sys.exit(3) gave ${exited.status} and printed\n${exited.stderr}`);
  // A program that only loads the output reports its errors itself.
  const loaded = lane.run("ruby", ["-e", `load ${JSON.stringify(join(output, "run.rb"))}; Main.main`, "uncaught"], { allowFailure: true });
  if (loaded.status !== 1 || loaded.stderr.includes("Haxe positions")) lane.fail(`a program that loads the output printed\n${loaded.stderr}`);
}

function pureRubyWithoutMap(output) {
  const plain = join(generated, "plain_without");
  lane.run("haxe", plainArgs(plain));
  if (existsSync(join(plain, RUBY_MAP)) || existsSync(join(plain, "hxruby", "source_map.rb"))) lane.fail("pure Ruby output has a map without the define");
  const ignored = [RUBY_MAP, "hxruby/source_map.rb", "_GeneratedFiles.json"];
  const added = sameFiles(plain, output, ignored);
  // The program loads one more file, and nothing else is different.
  same("changed files", added.changed, ["hx_loader.rb"]);
  const loader = (directory) => readFileSync(join(directory, "hx_loader.rb"), "utf8").split("\n").filter((line) => !line.includes("hxruby/source_map"));
  same("hx_loader.rb", loader(output), loader(plain));

  // The next compile without the define removes the two files.
  lane.run("haxe", plainArgs(output));
  if (existsSync(join(output, RUBY_MAP)) || existsSync(join(output, "hxruby", "source_map.rb"))) lane.fail("a compile without the define kept the old map");
  const twice = lane.run("haxe", plainArgs(output, ["-D", "reflaxe_ruby_source_map"]));
  const again = lane.run("haxe", plainArgs(output, ["-D", "reflaxe_ruby_source_map"]));
  if (/RHX\d/.test(twice.stderr + again.stderr)) lane.fail(`a second compile reports its own map:\n${twice.stderr}${again.stderr}`);
}

function namespaceRoot() {
  const output = join(generated, "rooted");
  lane.run("haxe", plainArgs(output, ["-D", "reflaxe_ruby_source_map", "-D", "reflaxe_ruby_namespace_root=Traced"]));
  const first = lane.run("ruby", [join(output, "run.rb")]).stdout.split("\n")[1];
  const marks = marksOf(plainFixture);
  if (!first.startsWith(`method ${marks["raise:method"]} `)) lane.fail(`below a namespace root: ${first}`);
  const top = lane.run("ruby", ["-e", `load ${JSON.stringify(join(output, "run.rb"))}; puts [defined?(::HXRuby), defined?(::HXRuby::SourceMap)].inspect`]).stdout;
  if (!top.trim().endsWith("[nil, nil]")) lane.fail(`the namespace root left constants at the top level: ${top.trim().split("\n").pop()}`);
}

function traceTask(output) {
  const marks = marksOf(plainFixture);
  const line = rubyLine(output, "cases.rb", "raise HxException.new(text)");
  const trace = (input, env = {}) => lane.run("ruby", ["-Ilib", "-e", 'require "hxruby/tasks"; HXRuby::Tasks.install; $stdin.reopen(ARGV.shift); Rake::Task["hxruby:trace"].invoke', input], {
    env: { ...process.env, HXRUBY_RUBY_OUTPUT_ROOT: output, ...env },
    allowFailure: true,
  });
  const input = join(generated, "trace.txt");
  writeFileSync(input, `/srv/app/cases.rb:${line}:in 'Cases#method': a (HxException)\n\tfrom /srv/app/unknown.rb:3\n`);
  same("the text", trace(input).stdout, `/srv/app/cases.rb:${line} (${marks["raise:method"]}):in 'Cases#method': a (HxException)\n\tfrom /srv/app/unknown.rb:3\n`);
  const [file, haxeLine] = marks["raise:method"].split(":");
  same("the document", JSON.parse(trace(input, { FORMAT: "json" }).stdout), {
    schemaVersion: 1,
    tool: "hxruby",
    task: "hxruby:trace",
    ok: true,
    frames: [{ ruby: { file: "/srv/app/cases.rb", line }, haxe: { file, line: Number(haxeLine) }, reason: null }],
  });
  // A log can have bytes that are not UTF-8, and a CI job often has no UTF-8 locale.
  writeFileSync(input, Buffer.concat([Buffer.from("caf\u00e9 "), Buffer.from([0xff]), Buffer.from(` /srv/app/cases.rb:${line}\n`)]));
  same("a text with a bad byte", trace(input, { LC_ALL: "C" }).stdout, `caf\u00e9 \ufffd /srv/app/cases.rb:${line} (${marks["raise:method"]})\n`);
  const missing = trace(input, { HXRUBY_RUBY_OUTPUT_ROOT: join(generated, "nothing") });
  if (missing.status !== 1 || !missing.stderr.includes("[hxruby:trace] No source map to read. Compile first")) lane.fail(`without a map: ${missing.status} ${missing.stderr}`);
}

function railsFiles() {
  const [mapped, again, without, checked] = ["mapped", "again", "without", "checked"].map((name) => join(generated, `rails_${name}`));
  const compile = (output, extra = []) => lane.run("haxe", [...railsHaxeArgs(join(railsFixture, "src_haxe"), output), ...extra]);
  compile(mapped);
  compile(again);
  compile(without, ["-D", "reflaxe_ruby_no_source_map"]);
  if (existsSync(join(without, "tmp"))) lane.fail("-D reflaxe_ruby_no_source_map wrote into tmp");
  same("files that the map changes", sameFiles(without, mapped, [RAILS_MAP]).changed, []);
  const text = readFileSync(join(mapped, RAILS_MAP), "utf8");
  same("a second compile", readFileSync(join(again, RAILS_MAP), "utf8"), text);
  if (text.includes(root)) lane.fail("the map contains an absolute path");
  // An old map would give wrong lines after a Haxe edit that keeps the Ruby text.
  compile(again, ["-D", "reflaxe_ruby_no_source_map"]);
  if (existsSync(join(again, RAILS_MAP))) lane.fail("-D reflaxe_ruby_no_source_map kept the old map");
  for (const list of [".railshx/manifest.json", "_GeneratedFiles.json"]) {
    if (readFileSync(join(mapped, list), "utf8").includes("source_map")) lane.fail(`${list} owns the map`);
  }
  for (const [file, entry] of Object.entries(JSON.parse(text).files)) {
    if (!existsSync(join(mapped, file))) lane.fail(`the map names ${file}, which does not exist`);
    for (const source of entry.sources) if (!source.startsWith(railsFixture)) lane.fail(`the map names ${source}, which the application does not own`);
  }

  // A compile that writes nothing, and a tmp that leads out of the application.
  compile(checked, ["--no-output"]);
  if (existsSync(join(checked, "tmp"))) lane.fail("--no-output wrote a map");
  const outside = join(generated, "outside");
  mkdirSync(outside);
  mkdirSync(checked, { recursive: true });
  symlinkSync(outside, join(checked, "tmp"));
  compile(checked);
  if (readdirSync(outside).length > 0) lane.fail("the compiler wrote the map through a link");
}

async function compileServer() {
  const work = join(generated, "edited");
  const output = join(generated, "warm");
  lane.run("cp", ["-R", join(root, railsFixture, "src_haxe"), work]);
  const server = await startOwnServer({ cwd: root });
  const args = railsHaxeArgs(relative(root, work), output);
  const connect = () => lane.run("haxe", ["--connect", String(server.port), ...args]);
  connect();
  const note = join(work, "models", "Note.hx");
  const before = readMap(output, RAILS_MAP);
  writeFileSync(note, readFileSync(note, "utf8").replace("@:railsModel", "// one more line\n@:railsModel"));
  // The compile server compares file times in whole seconds.
  const later = Date.now() / 1000 + 2;
  utimesSync(note, later, later);
  connect();
  const after = readFileSync(join(output, RAILS_MAP), "utf8");
  const moved = JSON.parse(after).files["app/models/note.rb"].lines;
  stopServers();
  same("the positions after an edit", moved, before.files["app/models/note.rb"].lines.map(([ruby, haxe]) => [ruby, haxe + 1]));
  const cold = join(generated, "cold");
  lane.run("haxe", railsHaxeArgs(relative(root, work), cold));
  same("the map of a cold compile", readFileSync(join(cold, RAILS_MAP), "utf8"), after);
}

function railsApp() {
  const app = lane.stage("compile and build the Rails app", () =>
    createApp(lane, {
      fixture: join(root, railsFixture),
      name: "rails_source_map",
      sources: railsFixture,
      requires: ["hxruby"],
      config: "    config.consider_all_requests_local = true\n    config.action_dispatch.show_exceptions = :all\n",
    }));
  if (!railsAvailable(lane, app)) return;
  const marks = marksOf(railsFixture);
  const env = { ...railsEnv, EXPECTED_POSITIONS: JSON.stringify(marks) };
  lane.stage("Rails: the error page, the log, a job and a mailer", () => {
    const result = lane.run("bundle", ["exec", "rails", "test", "test/integration"], { cwd: app, env });
    if (!/8 runs, \d+ assertions, 0 failures, 0 errors, 0 skips/.test(result.stdout)) lane.fail(`Rails did not run the eight tests:\n${result.stdout}`);
  });
  lane.stage("Rails: a failed Haxe test", () => {
    const result = lane.run("bundle", ["exec", "rails", "test", "test/generated"], { cwd: app, env, allowFailure: true });
    const line = (text) => rubyLine(app, "test/generated/note_haxe_test.rb", text);
    for (const expected of [
      `NoteHaxeTest#test_an_assertion_fails [test/generated/note_haxe_test.rb:${line("assert_equal(")} (${marks["fail:assertion"]})]:`,
      `test/generated/note_haxe_test.rb:${line(".broken()")} (${marks["at:test"]}):in `,
      ` (${marks["raise:test"]}):in `,
    ]) {
      if (!result.stdout.includes(expected)) lane.fail(`rails test does not show ${expected}\n${result.stdout}`);
    }
  });
  lane.stage("Rails: production loads nothing", () => {
    const code = 'puts [defined?(HXRuby::Railtie), defined?(HXRuby::ErrorPositions), defined?(HXRuby::SourceMap), Rails.backtrace_cleaner.clean(["#{Rails.root}/app/models/note.rb:10:in \'x\'"])].inspect';
    const production = (name) => lane.run("bundle", ["exec", "rails", "runner", code], {
      cwd: app,
      env: { ...env, RAILS_ENV: name, SECRET_KEY_BASE: "source-map-lane", DATABASE_URL: "sqlite3:db/test.sqlite3" },
    }).stdout.trim();
    const shown = production("development");
    if (!shown.includes(".hx:")) lane.fail(`development shows no Haxe line: ${shown}`);
    same("production", production("production"), `["constant", nil, nil, ["app/models/note.rb:10:in 'x'"]]`);
  });
}

// { "raise:name": "path/File.hx:12", ... } for every mark below `directory`.
function marksOf(directory) {
  const marks = {};
  for (const file of filesBelow(join(root, directory)).filter((name) => name.endsWith(".hx"))) {
    readFileSync(join(root, directory, file), "utf8").split("\n").forEach((text, index) => {
      for (const [, mark, offset] of text.matchAll(/(?<![`\w])((?:raise|at|fail):[a-z_]+)(?::\+(\d+))?/g)) {
        if (marks[mark]) lane.fail(`${mark} is marked twice`);
        marks[mark] = `${directory}/${file}:${index + 1 + Number(offset ?? 0)}`;
      }
    });
  }
  return marks;
}

// The number of the one Ruby line that is `text`, or that contains it when no line is.
function rubyLine(directory, file, text) {
  const lines = readFileSync(join(directory, file), "utf8").split("\n");
  const exact = lines.findIndex((line) => line.trim() === text);
  const found = exact === -1 ? lines.flatMap((line, index) => (line.includes(text) ? [index + 1] : [])) : [exact + 1];
  if (found.length !== 1) lane.fail(`${file} has ${text} on the lines ${found.join(", ")}`);
  return found[0];
}

function readMap(output, path) {
  return JSON.parse(readFileSync(join(output, path), "utf8"));
}

function filesBelow(directory) {
  return readdirSync(directory, { recursive: true, withFileTypes: true })
    .filter((entry) => entry.isFile())
    .map((entry) => relative(directory, join(entry.parentPath ?? entry.path, entry.name)))
    .sort();
}

// Both directories have the same files, apart from `ignored`. Returns those with other bytes.
function sameFiles(left, right, ignored) {
  const files = (directory) => filesBelow(directory).filter((file) => !ignored.includes(file));
  same("the list of files", files(right), files(left));
  return { changed: files(left).filter((file) => !readFileSync(join(left, file)).equals(readFileSync(join(right, file)))) };
}

function same(what, actual, expected) {
  const [left, right] = [actual, expected].map((value) => (typeof value === "string" ? value : JSON.stringify(value)));
  if (left !== right) lane.fail(`${what}:\n${left}\nand not\n${right}`);
}

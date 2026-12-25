#!/usr/bin/env node
"use strict";

// The typed texts of a locale file, from the YAML file to the page.
//
//   1. `src_haxe/i18n/Texts.hx` of the fixture is what the generator writes now.
//   2. A warm compile server sees an edited locale file: a changed sentence
//      writes no Haxe file, a renamed key is an error with a hint in the next
//      compile, and the repaired file compiles again.
//   3. Rails renders the fixture in two languages: plurals, values, escaping, a
//      key that one language lacks, the mail and a class outside the controllers.
//      It also calls each generated text through the i18n gem with the values
//      that the generated type asks for, so the rules of HXRuby::LocaleFiles are
//      those of the gem.
//
// test/snapshots/m1/rails_translations shows the Ruby and ERB.

const { cpSync, existsSync, mkdirSync, readFileSync, rmSync, statSync, utimesSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { startOwnServer, stopServers } = require("./lib/haxe-server");
const { createApp, createLane, haxeArgs, railsAvailable, root, runRailsTests } = require("./lib/small-rails-app");

const lane = createLane("rails-translations");
const fixture = join(root, "test", "fixtures", "rails_translations");
const work = join(root, "test", ".generated", "rails_translations_edit");
const texts = join(work, "src_haxe", "i18n", "Texts.hx");
const locale = join(work, "config", "locales", "en.yml");

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    stopServers();
    process.exit(1);
  });
}

main().then(stopServers, (error) => {
  stopServers();
  lane.fail(error.stack ?? error);
});

async function main() {
  rmSync(work, { force: true, recursive: true });
  mkdirSync(work, { recursive: true });
  for (const part of ["config", "src_haxe"]) cpSync(join(fixture, part), join(work, part), { recursive: true });
  lane.stage("the generated texts are current", () => {
    rmSync(texts);
    ruby('HXRuby::Generators::Translations.run(["--root", ".", "--output", "src_haxe/i18n/Texts.hx"])');
    const committed = join(fixture, "src_haxe", "i18n", "Texts.hx");
    if (process.env.UPDATE_TRANSLATIONS === "1") cpSync(texts, committed);
    if (!existsSync(committed) || readFileSync(texts, "utf8") !== readFileSync(committed, "utf8")) {
      lane.fail("test/fixtures/rails_translations/src_haxe/i18n/Texts.hx is not what the generator writes. Run UPDATE_TRANSLATIONS=1 node scripts/ci/rails-translations.js and review the change.");
    }
  });
  await lane.stage("a warm compile server sees an edited locale file", editedLocaleFile);
  const app = lane.stage("compile and build the app", () => createApp(lane, { fixture, name: "rails_translations", config: "    config.i18n.fallbacks = false\n" }));
  if (!railsAvailable(lane, app)) return;
  lane.stage("rails tests", () => runRailsTests(lane, app));
}

async function editedLocaleFile() {
  const server = await startOwnServer({ cwd: work });
  const compile = () => {
    const result = lane.run("haxe", ["--connect", String(server.port), ...haxeArgs(join(work, "src_haxe"), join(work, "out"))], { cwd: work, allowFailure: true });
    return { ok: result.status === 0, output: `${result.stdout}${result.stderr}` };
  };
  // The compile server compares file times in whole seconds, and this lane can
  // write the file twice in one second.
  let editClock = Date.now() / 1000;
  const refresh = () => {
    const output = ruby("HXRuby::Generators::Translations::Refresh.new(root: '.').call").stdout;
    if (output !== "") {
      editClock += 2;
      utimesSync(texts, editClock, editClock);
    }
    return output;
  };
  const edit = (from, to) => {
    const source = readFileSync(locale, "utf8");
    if (!source.includes(from)) lane.fail(`en.yml does not contain ${from}`);
    writeFileSync(locale, source.replace(from, to));
  };
  if (!compile().ok) lane.fail("the first compile failed");

  const before = statSync(texts).mtimeMs;
  edit('title: "Notes"', 'title: "All notes"');
  if (refresh() !== "" || statSync(texts).mtimeMs !== before) lane.fail("a changed sentence wrote the Haxe file again");

  edit("greeting:", "welcome:");
  if (!refresh().includes("src_haxe/i18n/Texts.hx")) lane.fail("a renamed key did not write the Haxe file");
  const failed = compile();
  if (failed.ok || !/IndexView\.hx:\d+: characters .* has no field greeting/.test(failed.output)) {
    lane.fail(`the compile after a renamed key gave:\n${failed.output}`);
  }
  const hint = ruby(`puts HXRuby::DiagnosticHints.messages(${JSON.stringify(failed.output.trim())}, root: ".")`).stdout;
  if (!hint.includes("`greeting` is not a key at this level")) lane.fail(`the renamed key has no hint: ${hint}`);

  edit("welcome:", "greeting:");
  refresh();
  const repaired = compile();
  if (!repaired.ok) lane.fail(`the compile after the repair failed:\n${repaired.output}`);
}

function ruby(code) {
  return lane.run("ruby", ["-I", join(root, "lib"), "-e", `require "hxruby/diagnostic_hints"; ${code}`], { cwd: work });
}

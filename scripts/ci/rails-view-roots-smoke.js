#!/usr/bin/env node

// RailsHx view-root smoke (std/rails/macros/RailsViewRoots.hx).
//
// `Template.existing`, `Component.existing` and `StreamTarget.existing` check
// that a Rails-owned ERB file exists. Where they look depends on the working
// directory, the class path form and `ruby_output`, which a snapshot cannot
// show. Each case below builds a small app layout under test/.generated and
// compiles it from the directory that a real build would use:
//
//   1. Generated-app shape: the compile runs in the Rails root with a relative
//      `-cp src_haxe` and `ruby_output=.`. All three references find
//      `app/views` there, without a warning. (Before the shared resolver, a
//      relative class path never reached the working directory, so this
//      layout failed.)
//   2. A template only in `app/views` above the working directory, reached
//      through an absolute class path as before: the compile passes with one
//      RHX2015 warning for each reference, and
//      `-D reflaxe_ruby_strict_view_roots` makes it an error.
//   3. The same layout with a relative class path: the earlier walk never
//      reached that directory, so the reference still fails with the
//      unchanged "could not find" error. The bound accepts nothing new.
//   4. The `ruby_output` Rails app: sources in a sibling Haxe project and the
//      template in the Rails app that the compile writes into.
//
// The compile server side (a deleted or edited ERB file must fail the next
// warm compile) is in `npm run test:warm-server-parity`.

const { existsSync, mkdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const workRoot = join(root, "test", ".generated", "rails_view_roots");
const strictDefine = "reflaxe_ruby_strict_view_roots";
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source for the view-root smoke.");
}
rmSync(workRoot, { force: true, recursive: true });

const badgeErb = '<span id="legacy-badge"><%= label %></span>\n';
const mainSource = [
  "import rails.action_view.Component;",
  "import rails.action_view.Template;",
  "import rails.turbo.StreamTarget;",
  "",
  "typedef BadgeLocals = {",
  "\tvar label:String;",
  "}",
  "",
  "class Main {",
  "\tstatic function main():Void {",
  '\t\tvar badge:Template<BadgeLocals> = Template.existing("legacy/badge");',
  '\t\tvar card:Component<BadgeLocals> = Component.existing("legacy/badge", "body");',
  '\t\tvar target:StreamTarget = StreamTarget.existing("legacy/badge", "legacy-badge");',
  '\t\tSys.println(badge.templatePath + " " + card.templatePath + " " + target);',
  "\t}",
  "}",
  "",
].join("\n");
const apis = ["Template.existing", "Component.existing", "StreamTarget.existing"];

// 1. Generated-app shape.
const app = join(workRoot, "generated_app");
write(join(app, "app", "views", "legacy", "_badge.html.erb"), badgeErb);
write(join(app, "src_haxe", "Main.hx"), mainSource);
const appResult = compile({ cwd: app, classPath: "src_haxe", output: "." });
expectSuccess(appResult, "the generated-app layout");
expectNoOutsideWarning(appResult, "the generated-app layout");

// 2. Above the working directory, absolute class path.
const outer = join(workRoot, "outer");
const project = join(outer, "project");
write(join(outer, "app", "views", "legacy", "_badge.html.erb"), badgeErb);
write(join(project, "src", "Main.hx"), mainSource);
const warned = compile({ cwd: project, classPath: join(project, "src"), output: "out_warned" });
expectSuccess(warned, "a template above the working directory (absolute class path)");
for (const api of apis) {
  const pattern = new RegExp(`Warning : \\[RHX2015\\] ${api.replace(".", "\\.")} found the Rails ERB template for \`legacy/badge\` only at [^\\n]*outer/app/views/legacy/_badge\\.html\\.erb, outside the project\\. [^\\n]*${strictDefine} to make it an error now\\.`, "g");
  const matches = output(warned).match(pattern) ?? [];
  if (matches.length !== 1) {
    report(warned);
    fail(`Expected one RHX2015 warning for ${api}, found ${matches.length}.`);
  }
}
const strict = compile({ cwd: project, classPath: join(project, "src"), output: "out_strict", defines: [strictDefine] });
if (strict.status === 0 || !/\[RHX2015\] Template\.existing found the Rails ERB template for `legacy\/badge` only at/.test(output(strict))) {
  report(strict);
  fail(`-D ${strictDefine} did not turn RHX2015 into a compile error.`);
}
if (/Warning : \[RHX2015\]/.test(output(strict))) {
  report(strict);
  fail(`-D ${strictDefine} still reported RHX2015 as a warning.`);
}

// 3. Same layout, relative class path: never searched, before or now.
const relative = compile({ cwd: project, classPath: "src", output: "out_relative" });
if (relative.status === 0 || !output(relative).includes("Template.existing could not find a Rails ERB template for `legacy/badge` under app/views or rails/app/views.")) {
  report(relative);
  fail("A template above the working directory was accepted through a relative class path.");
}
expectNoOutsideWarning(relative, "the relative class path layout");

// 4. The ruby_output Rails app.
const mono = join(workRoot, "mono");
write(join(mono, "rails", "app", "views", "legacy", "_badge.html.erb"), badgeErb);
write(join(mono, "haxe", "src", "Main.hx"), mainSource);
const anchored = compile({ cwd: join(mono, "haxe"), classPath: "src", output: "../rails" });
expectSuccess(anchored, "a template in the ruby_output Rails app");
expectNoOutsideWarning(anchored, "the ruby_output layout");

console.log("[rails-view-roots] OK: project roots, RHX2015 above the working directory, strict define, relative class paths, and ruby_output");

function compile({ cwd, classPath, output: rubyOutput, defines = [] }) {
  const result = spawnSync("haxe", [
    "-D",
    `ruby_output=${rubyOutput}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_rails",
    ...defines.flatMap((define) => ["-D", define]),
    "-cp",
    join(root, "src"),
    "-cp",
    classPath,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    "Main",
  ], { cwd, encoding: "utf8" });
  if (result.error) {
    fail(`haxe failed to start: ${result.error.message}`);
  }
  return result;
}

function expectSuccess(result, label) {
  if (result.status !== 0) {
    report(result);
    fail(`Compiling ${label} failed.`);
  }
}

function expectNoOutsideWarning(result, label) {
  if (output(result).includes("[RHX2015]")) {
    report(result);
    fail(`${label} reported RHX2015, but its template is inside the project.`);
  }
}

function write(path, content) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
}

function output(result) {
  return `${result.stdout ?? ""}\n${result.stderr ?? ""}`;
}

function report(result) {
  process.stdout.write(result.stdout ?? "");
  process.stderr.write(result.stderr ?? "");
}

function fail(message) {
  console.error(`[rails-view-roots] ${message}`);
  process.exit(1);
}

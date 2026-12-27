// Errors in code of the user that a RailsHx macro types itself.
//
// Why this module exists: a macro such as `beforeAction(method)` or
// `ViewMacro.renderTemplate(...)` needs the type of a method or of a value. When
// it asked Haxe for that type directly, Haxe printed only the first message of
// an error ("Could not find a suitable overload"), or the macro printed a
// message of its own. The line with the name of the wrong column was missing.
// `reflaxe.macros.UserCode` gives such code back to the ordinary compile. Every
// smoke that owns one of these macros calls `expectUserCodeErrors`.
//
// Contract: `sources` is a map of file name to lines. One compile of `Main` must
// fail and print each entry of `expected` as `{ file, at, message }`: the
// diagnostic line starts at the text `at`, which occurs once in the file, and
// contains `message`. No line may contain an entry of `forbidden`. All faults
// are in one compile, so a fault that ends it early hides the others. The
// function ends the process with a message on a failure.

const { mkdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join } = require("node:path");

// A model and a view that the faulty code uses.
const userCodeModels = {
  "models/Entry.hx": [
    "package models;",
    '@:railsModel("entries")',
    "class Entry extends rails.active_record.Base<Entry> {",
    '\t@:railsColumn({primaryKey: true, dbType: "bigint"}) public var id:Int;',
    "\t@:railsColumn public var title:String;",
    "}",
  ],
  "views/EntryView.hx": [
    "package views;",
    "typedef EntryLocals = {var name:String;}",
    '@:railsTemplate("entries/show")',
    '@:railsTemplateAst("render")',
    "class EntryView {",
    "\tpublic static function render(locals:EntryLocals):rails.action_view.HtmlNode {",
    "\t\treturn <p>${locals.name}</p>;",
    "\t}",
    "}",
  ],
};

/** The line that names the field of `Entry.where({field: ...})`; the first line of that error does not. */
const wrongColumn = (file, field) => ({ file, at: `${field}: "x"`, message: `has extra field ${field}` });

function expectUserCodeErrors({ label, dir, sources, expected, forbidden = [], compile }) {
  rmSync(dir, { force: true, recursive: true });
  for (const [path, lines] of Object.entries(sources)) {
    mkdirSync(dirname(join(dir, path)), { recursive: true });
    writeFileSync(join(dir, path), `${lines.join("\n")}\n`);
  }
  const result = compile(dir);
  const output = `${result.stdout}\n${result.stderr}`;
  const problems = result.status === 0 ? ["the compile passed"] : [];
  for (const { file, at, message } of expected) {
    const lines = sources[file];
    const index = lines.findIndex((line) => line.includes(at));
    const position = `${file}:${index + 1}: characters ${lines[index].indexOf(at) + 1}-`;
    if (!output.split("\n").some((line) => line.includes(position) && line.includes(message))) {
      problems.push(`no "${message}" at ${position}`);
    }
  }
  for (const text of [...forbidden, "Uncaught exception"]) {
    if (output.includes(text)) problems.push(`the output contains "${text}"`);
  }
  if (problems.length > 0) {
    process.stdout.write(output);
    console.error(`${label}: errors of user code in a macro:\n  ${problems.join("\n  ")}`);
    process.exit(1);
  }
}

module.exports = { expectUserCodeErrors, userCodeModels, wrongColumn };

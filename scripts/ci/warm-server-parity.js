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
 * The exit status and the printed diagnostics must be equal too, and a failed
 * compile must leave the earlier output as it was. Steps with `run` also
 * execute the warm output, and Rails scenarios check the ownership manifest
 * against the disk.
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
 * - session: make and correct a Haxe type error, a Ruby compiler error and
 *           an error of `reflaxe_ruby_strict_types`; change a define and
 *           change it back; send completion requests.
 * - rails-session: the same in Rails mode, with `RHX` codes. It also
 *           references a Rails-owned ERB partial through `Template.existing`
 *           and `StreamTarget.existing`, then removes its target id and
 *           deletes it: the warm compile must fail like the fresh one, which
 *           needs the file dependency that `RailsViewRoots` registers.
 * - warnings: each kind of warning that is printed while Haxe types a module
 *           (`reflaxe.macros.TypingWarnings`). Compiles again without a change
 *           and after an edit in another file, where Haxe does not type the
 *           faulty module again, makes an error there, and corrects the faults.
 * - editor: hover, go to definition, completion, signature help and find
 *           references at each kind of expression inside HHX markup. Each
 *           answer must name the user's code, not the nodes that the HHX macro
 *           generates. Also checks the position of a type error in markup.
 * - projects: two projects with their own `build.hxml` on one server.
 * - rails:  add and delete an `@:railsTemplate` view, a controller and a
 *           model; edit a controller body.
 * - cli:    `examples/rubyhx_cli`, the example where a body edit dropped
 *           about 50 requires from the loader.
 * - todoapp: `examples/todoapp_rails`; edit a controller body, add and
 *           delete a view.
 * - client: the Genes client of the todoapp, from its `build-client.hxml`.
 *           JavaScript modules, source maps and `.d.ts` files.
 *
 * Options:
 *   --define NAME      extra define for every compile (repeatable). With
 *                      `reflaxe_ruby_unsafe_partial_server_generation` the gate
 *                      shows the failures it exists to catch.
 *   --only NAME        run one scenario.
 *   --keep-going       report every failing step instead of the first.
 *   --timings          print the duration of each compile.
 */

const { createHash } = require("node:crypto");
const { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, utimesSync, writeFileSync } = require("node:fs");
const { dirname, join, relative, resolve } = require("node:path");
const { killProcessGroup, reflaxeCandidates, spawnBounded, spawnSyncBounded } = require("./lib/haxe-compile");
const { canConnect, describeServer, startOwnServer, startServer, stopServer, stopServers } = require("./lib/haxe-server");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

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

// Fields of a step, all optional except `label`:
// - edit(src): changes the source copy with `write`, `remove`, `replace` and
//   `insertInto`.
// - project: the source copy to use; each name gets its own.
// - defines, classPaths, out: the options of this step only. The next step has
//   the options of the scenario again.
// - display: editor requests to send before the compile. See `displayProblems`.
// - entry: the name of the JavaScript entry file (client scenario only).
// - run: arguments for `ruby run.rb`, and the expected status and output.
// - expectError: the pattern of the error that must stop the compile.
// - expectWarning, expectFiles, expectNoFiles: what a good compile must give.
//   `expectWarning` can be a list of patterns.
// - anyOrder: the diagnostics must have the same lines, in any order. A partial
//   rebuild prints the messages of the modules that it types first.
// - sameOutput: this step does not change the output. For every other step the
//   gate checks that it does.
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
// An editor buffer that a user has not saved and that does not parse.
const incompleteCallText = "new Shapes(1, 2).";
const incompleteCall = (saved) => saved.replace("Sys.println(", `${incompleteCallText}\n\t\tSys.println(`);
// Each warning of the fixture `warnings`: the sites in the macros of RailsHx, a
// deprecated type and an unused case (typing), and a deprecated function.
const typingWarnings = [
  /RHX2009\].*other/,
  /RHX2009\].*note/,
  /RHX2015\]/,
  /RHX2016\].*mood/,
  /RHX2016\].*tier/,
  /RHX2017\]/,
  /Signal_::ReportsController/,
  /WDeprecated.*Use String/,
  /WUnusedPattern/,
  /WDeprecated.*Use describe/,
];
// Editor requests in `editor/views/TripView.hx`. `|` in `at` is the cursor.
const inTrip = (method, at, expect, covers) => ({ method: `display/${method}`, file: "views/TripView.hx", at, expect, covers });
const hover = (at, type, covers) => inTrip("hover", at, new RegExp(`"item":\\{.*"type":\\{"kind":"\\w+","args":\\{"path":\\{"typeName":"${type}"`), covers);
const definition = (at, file, covers) => inTrip("definition", at, new RegExp(`"file":"[^"]*/${file}"`), covers);
const completion = (at, name) => inTrip("completion", at, new RegExp(`"name":"${name}"`));
const unsaved = (request, from, to) => ({ ...request, contents: (saved) => replaceOnce(saved, from, to) });
const editorRequests = [
  // Ordinary code in the same file shows what an answer must look like.
  hover("heading = locals.ti|tle;", "String", "locals.title"),
  definition("anchor(hea|ding,", "TripView.hx", "heading"),
  completion("heading = locals.|title;", "stops"),
  // Attribute values, and expressions after characters that take several bytes.
  hover("title=${loc|als.title}", "TripLocals", "locals"),
  hover("title=${locals.ti|tle}", "String", "locals.title"),
  definition("title=${locals.ti|tle}", "TripView.hx", "title"),
  definition("<section id=${TripText.STO|PS_ID}", "TripText.hx", "STOPS_ID"),
  // A typed attribute name, without a value and before one.
  definition("<b ${TripText.LIST|_HOOK}>", "TripText.hx", "LIST_HOOK"),
  hover("<b ${TripText.LIST_HO|OK}>", "String"),
  completion("<b ${TripText.|LIST_HOOK}>", "STATE_HOOK"),
  definition("STATE_HOOK}=${locals.ti|tle}", "TripView.hx", "title"),
  hover("🚆 ${locals.ti|tle}", "String", "locals.title"),
  hover("${ locals.sto|ps.length }", "Array", "locals.stops"),
  inTrip("references", "title=${locals.ti|tle}", /"line":47\b/),
  // Calls.
  definition("${TripText.anc|hor(locals.title, 2)}", "TripText.hx", "anchor"),
  definition("anchor(locals.ti|tle, 2)}", "TripView.hx", "title"),
  inTrip("signatureHelp", "anchor(locals.title, |2)}", /"activeParameter":1,.*"name":"level"/),
  // Control flow: both branches, the loop variable and its uses.
  hover("<if ${locals.op|en}>", "Bool", "locals.open"),
  hover("<b>closed</b> <i>${locals.ti|tle.length}", "String", "locals.title"),
  hover("<for ${st|op in locals.stops}>", "TripStop", "stop"),
  definition("<for ${stop in locals.sto|ps}>", "TripView.hx", "stops"),
  definition("data-nights=${st|op.nights}", "TripView.hx", "stop"),
  definition("${stop.ci|ty}", "TripView.hx", "city"),
  hover('"long" : locals.ti|tle}', "String", "locals.title"),
  hover("item -> it|em.city", "TripStop", "item"),
  // Arguments that the macro gives in another order than the source.
  hover("(${locals.sto|ps.length})</link_to>", "Array", "locals.stops"),
  definition("Template.of(City|View)", "CityView.hx", "CityView"),
  definition("<partial template=${City|View}", "CityView.hx", "CityView"),
  hover("{city: locals.ti|tle}} />", "String", "locals.title"),
  definition("RailsComponent.of(Stop|View", "StopView.hx", "StopView"),
  hover("Slot.content()}}>${locals.ti|tle}", "String", "locals.title"),
  // A tag name stands for the constructor that the tag compiles to.
  definition("<lin|k_to url", "HtmlNode.hx", "LinkTo"),
  // Attribute names: of an HTML tag, and of a Rails tag that already has some.
  unsaved(completion("<section | id=", "aria-label"), "<section id=", "<section  id="),
  unsaved(completion("<link_to | url", "text"), "<link_to url", "<link_to  url"),
  // Completion directly before a name that is there already.
  completion("title=${locals.|title}", "stops"),
  completion("anchor(locals.|title, 2)}", "stops"),
  completion("{city: locals.|title}} />", "stops"),
  completion("item -> item.|city)", "nights"),
  // Buffers that do not compile yet.
  unsaved(completion("<if ${locals.|}>", "stops"), "<if ${locals.open}>", "<if ${locals.}>"),
  unsaved(completion("<if ${|}>", "locals"), "<if ${locals.open}>", "<if ${}>"),
  unsaved(completion("<b ${TripText.|}>", "STATE_HOOK"), "<b ${TripText.LIST_HOOK}>", "<b ${TripText.}>"),
  unsaved(inTrip("signatureHelp", "anchor(locals.title, |)}", /"signatures":.*"name":"level"/), "anchor(locals.title, 2)", "anchor(locals.title, )"),
  // The same without a compile server.
  { ...hover("title=${locals.ti|tle}", "String", "locals.title"), server: false },
];
// The client scenario adds a module to the todoapp client. `unused` is code that
// dead code elimination removes until the client calls it.
const clientProbe = (name) => `package client;

class ${name} {
	public static function label():String {
		return "probe";
	}

	public static function unused():String {
		return "called later";
	}
}
`;
const clientCall = (expression) => `js.Browser.console.log(${expression});`;
const dynamicImportCall = "genes.Genes.dynamicImport(ClientProbe -> ClientProbe.label());";
const clientEntry = "_todo_client_tmp.js";
const scenarios = [
  {
    name: "pure",
    fixture: join(fixtureRoot, "pure"),
    steps: [
      { label: "first compile", run: { stdout: "hello warm\nbase\n" } },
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
    // One editing session: errors, define changes and editor requests between
    // compiles into one output directory.
    name: "session",
    fixture: join(fixtureRoot, "session"),
    steps: [
      { label: "first compile" },
      {
        label: "make a Haxe type error, and add a class",
        edit: (src) => {
          src.write("Extra.hx", "class Extra {\n\tpublic static var label:String = \"extra\";\n}\n");
          src.replace("Shapes.hx", "return width * height;", "return Extra.label;");
        },
        expectError: /Shapes\.hx:\d+: .*String should be Int/,
      },
      {
        label: "correct the type error",
        edit: (src) => src.replace("Shapes.hx", "return Extra.label;", "return width * height + Extra.label.length;"),
        expectFiles: ["extra.rb"],
      },
      {
        // This error comes from the Ruby compiler when typing is complete and
        // a part of the program is already lowered.
        label: "make a Ruby compiler error",
        edit: (src) => {
          src.remove("Extra.hx");
          src.write("Named_Shape.hx", "class Named_Shape {\n\tpublic static var label:String = \"clash\";\n}\n");
          src.replace("Shapes.hx", "Extra.label.length", "Named_Shape.label.length");
        },
        expectError: /both compile to the Ruby file `named_shape\.rb`/,
      },
      {
        // The correction gives a superclass method a new Ruby name and changes
        // an enum. The failed compile had read both declarations into its
        // per-build data (RubyTypeSnapshots, RubyFieldBodies).
        label: "correct the compiler error, and change declarations",
        edit: (src) => {
          src.remove("Named_Shape.hx");
          src.replace("Shapes.hx", "return width * height + Named_Shape.label.length;", "return width * height;");
          src.replace("Shapes.hx", "public var width:Int;", "public var width:Int;\n\tpublic var depth:Int = 7;");
          src.replace("Shapes.hx", "public function area", '@:native("surface") public function area');
          src.replace("Shapes.hx", "Square(side:Int);", "Square(edge:Int, tag:String);");
          src.replace("Main.hx", "Square(3)", "Square(3, \"t\")");
        },
        expectNoFiles: ["extra.rb"],
      },
      { label: "change the profile to portable", defines: ["reflaxe_ruby_profile=portable"] },
      { label: "change the profile back" },
      { label: "add reflaxe_ruby_string_key_structures", defines: ["reflaxe_ruby_string_key_structures"] },
      { label: "remove reflaxe_ruby_string_key_structures" },
      { label: "change to Rails mode", defines: ["reflaxe_ruby_rails"] },
      { label: "change back from Rails mode" },
      {
        // The rule reads the typed program, so it must also see a module that
        // the server does not type again.
        label: "add an untyped variable, with reflaxe_ruby_strict_types",
        defines: ["reflaxe_ruby_strict_types"],
        edit: (src) => {
          src.write("Loose.hx", "class Loose {\n\tpublic static var value:Dynamic = 1;\n}\n");
          src.replace("Main.hx", "static function main():Void {", "static function main():Void {\n\t\tSys.println(Loose.value);");
        },
        expectError: /Loose\.hx:2: .*\[RHX2048\] value has the type Dynamic/,
      },
      {
        label: "edit another file, and keep the untyped variable",
        defines: ["reflaxe_ruby_strict_types"],
        edit: (src) => src.replace("Main.hx", "Sys.println(Loose.value);", "Sys.println(\"loose\");\n\t\tSys.println(Loose.value);"),
        expectError: /Loose\.hx:2: .*\[RHX2048\] value has the type Dynamic/,
      },
      {
        label: "give the variable a type",
        defines: ["reflaxe_ruby_strict_types"],
        edit: (src) => src.replace("Loose.hx", "value:Dynamic", "value:Int"),
        expectFiles: ["loose.rb"],
      },
      {
        // The server gives the body of a function back as a block with another
        // type. The rule read that type as a value of the user, so the second
        // rebuild of an app with the define failed.
        label: "add a function value, with reflaxe_ruby_strict_types",
        defines: ["reflaxe_ruby_strict_types"],
        edit: (src) => {
          src.write("Measure.hx", "class Measure {\n\tpublic static function twice<T>(measure:Void->T):Array<T> {\n\t\treturn [measure(), measure()];\n\t}\n\n\tpublic static function run():Void {\n\t\ttwice(() -> Loose.value);\n\t}\n}\n");
          src.replace("Main.hx", "Sys.println(\"loose\");", "Measure.run();");
        },
        expectFiles: ["measure.rb"],
      },
      {
        label: "edit another file, and keep the function value",
        defines: ["reflaxe_ruby_strict_types"],
        edit: (src) => src.replace("Main.hx", "Measure.run();", "Sys.println(\"measured\");\n\t\tMeasure.run();"),
      },
      {
        label: "answer completion in an unsaved, incomplete buffer",
        sameOutput: true,
        // An editor first tells the server that the buffer changed.
        display: [
          { method: "server/invalidate", file: "Main.hx", after: "", expect: /"result":/ },
          { file: "Main.hx", contents: incompleteCall, after: incompleteCallText, expect: /"name":"depth"/ },
        ],
      },
      {
        label: "answer completion after an edit that no compile has seen",
        // The override in `NamedShape.hx`, which is not edited, takes its
        // keyword arguments from the new metadata of the superclass.
        edit: (src) => {
          src.replace("Shapes.hx", "public var depth:Int = 7;", "public var height3:Int = 9;");
          src.replace("Shapes.hx", "public function scaled", "@:rubyKwargs public function scaled");
        },
        display: [{ file: "Main.hx", contents: incompleteCall, after: incompleteCallText, expect: /"name":"height3"/ }],
      },
    ],
  },
  {
    // The same kind of session in Rails mode, where the diagnostics have codes
    // and the HHX macro also runs for editor requests.
    name: "rails-session",
    fixture: join(fixtureRoot, "rails"),
    rails: true,
    defines: ["reflaxe_ruby_strict_examples", "reflaxe_ruby_rails"],
    steps: [
      { label: "first compile" },
      {
        label: "make an artifact variable public (a warning)",
        edit: (src) => src.replace("controllers/NotesController.hx", "public function index", "public var note:String;\n\n\tpublic function index"),
        expectWarning: /Warning : \[RHX2033\]/,
      },
      { label: "add the strict define that makes it an error", defines: ["reflaxe_ruby_strict_public_artifact_variables"], expectError: /\[RHX2033\]/ },
      { label: "remove the strict define", sameOutput: true, expectWarning: /Warning : \[RHX2033\]/ },
      {
        label: "make a compiler error with a code, and add a model",
        edit: (src) => {
          src.write("models/Tag.hx", "package models;\n\n@:railsModel(\"tags\")\nclass Tag extends rails.active_record.Base<Tag> {\n\t@:railsColumn\n\tpublic var name:String;\n\n\tpublic function new() {\n\t\tsuper();\n\t\tname = \"x\";\n\t}\n}\n");
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "models.Tag", "views.NoteView"]));
        },
        expectError: /\[RHX2028\]/,
      },
      {
        label: "correct the compiler error",
        edit: (src) => src.replace("models/Tag.hx", "\t\tname = \"x\";\n", ""),
        expectFiles: ["app/models/tag.rb"],
      },
      {
        label: "answer completion in an edited view",
        edit: (src) => src.replace("views/NoteView.hx", 'class="note"', 'class="note wide"'),
        display: [{ file: "views/NoteView.hx", contents: (saved) => saved.replace("${locals.title}", "${locals.}"), after: "${locals.", expect: /"name":"title"/ }],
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
        sameOutput: true,
        edit: (src) => src.write(legacyBadgePath, legacyBadgeErb),
      },
    ],
  },
  {
    // Haxe does not type an unchanged module again, so a warning of its build
    // macro or of a macro call in it is printed again only from its metadata.
    name: "warnings",
    fixture: join(fixtureRoot, "warnings"),
    rails: true,
    // The compile runs in the project, and the ERB file lies above it (RHX2015).
    inProject: true,
    defines: ["reflaxe_ruby_rails"],
    steps: [
      { label: "first compile", edit: (src) => src.write("../../app/views/legacy/_badge.html.erb", "<b><%= label %></b>\n"), expectWarning: typingWarnings },
      { label: "no change", sameOutput: true, expectWarning: typingWarnings },
      { label: "edit another file", edit: (src) => src.replace("Quiet.hx", '"quiet"', '"edited"'), expectWarning: typingWarnings },
      {
        label: "make an error in the other file",
        edit: (src) => src.replace("Quiet.hx", '"edited"', "7"),
        expectError: /Quiet\.hx:\d+: .*Int should be String/,
        anyOrder: true,
      },
      { label: "correct the error", sameOutput: true, edit: (src) => src.replace("Quiet.hx", "7", '"edited"'), expectWarning: typingWarnings },
      {
        label: "correct the faults of two modules",
        edit: (src) => {
          src.replace("models/AuditLog.hx", "extends rails.active_record.Base<AuditLog> {}", "extends rails.active_record.Base<AuditLog> {\n\t@:railsColumn\n\tpublic var note:String;\n}");
          src.replace("HaxeWarnings.hx", '\t\t\tcase 1: "never";\n', "");
        },
        anyOrder: true,
      },
      {
        // `Quiet.hx` changes, so the two corrected modules come from the cache.
        label: "edit another file again",
        edit: (src) => src.replace("Quiet.hx", '"edited"', '"quiet"'),
        expectWarning: typingWarnings.filter((warning) => !/RHX2017|WUnusedPattern/.test(warning.source)),
        anyOrder: true,
      },
    ],
  },
  {
    // An editor in a view: questions about the markup, then a type error in it.
    name: "editor",
    fixture: join(fixtureRoot, "editor"),
    rails: true,
    defines: ["reflaxe_ruby_strict_examples", "reflaxe_ruby_rails"],
    steps: [
      { label: "first compile" },
      { label: "answer editor requests in a view", sameOutput: true, display: editorRequests },
      {
        label: "make a type error in markup",
        edit: (src) => src.replace("views/TripView.hx", "${ locals.stops.length }", "${ locals.stopz }"),
        // The exact range of `stopz`: the space after the brace counts.
        expectError: /views\/TripView\.hx:28: characters 45-50 : views\.TripLocals has no field stopz/,
      },
      {
        label: "correct the type error",
        sameOutput: true,
        edit: (src) => src.replace("views/TripView.hx", "${ locals.stopz }", "${ locals.stops.length }"),
      },
      {
        // Only the build macro of the view reads the constant, so the server
        // must know that the unchanged view depends on this file.
        label: "change the constant behind a typed attribute name",
        edit: (src) => src.replace("views/TripText.hx", '"data-trip-list"', '"data-trip-rows"'),
      },
      {
        label: "rename the constant and leave the view as it is",
        edit: (src) => src.replace("views/TripText.hx", "LIST_HOOK", "ROWS_HOOK"),
        expectError: /views\/TripView\.hx:31: characters 19-28 : Class<views\.TripText> has no field LIST_HOOK/,
      },
    ],
  },
  {
    // Two user projects on one server, each with its own build.hxml, the same
    // module names and the same relative output path.
    name: "projects",
    fixture: join(fixtureRoot, "pure"),
    hxml: true,
    steps: [
      { label: "first project", project: "one", run: { stdout: "hello warm\nbase\n" } },
      {
        label: "second project",
        project: "two",
        edit: (src) => src.replace("Greeter.hx", '"hello " + name', '"second " + name'),
        run: { stdout: "second warm\nbase\n" },
      },
      { label: "first project again", project: "one", sameOutput: true, run: { stdout: "hello warm\nbase\n" } },
      {
        label: "error in the first project",
        project: "one",
        edit: (src) => src.replace("Greeter.hx", '"hello " + name', "name.length"),
        expectError: /Int should be String/,
      },
      {
        label: "edit the second project",
        project: "two",
        edit: (src) => src.replace("Registry.hx", '["base"]', '["two"]'),
        run: { stdout: "second warm\ntwo\n" },
      },
      {
        label: "correct the first project",
        project: "one",
        edit: (src) => src.replace("Greeter.hx", "name.length", '"fixed " + name'),
        run: { stdout: "fixed warm\nbase\n" },
      },
      { label: "change the output directory", project: "one", out: "out/moved", sameOutput: true, run: { stdout: "fixed warm\nbase\n" } },
      {
        label: "add a class path that shadows a class",
        project: "one",
        edit: (src) => src.write("../override/Greeter.hx", 'class Greeter {\n\tpublic static function greet(name:String):String {\n\t\treturn "shadow " + name;\n\t}\n}\n'),
        classPaths: ["src", "override"],
        run: { stdout: "shadow warm\nbase\n" },
      },
      { label: "remove the class path", project: "one", run: { stdout: "fixed warm\nbase\n" } },
    ],
  },
  {
    name: "rails",
    fixture: join(fixtureRoot, "rails"),
    rails: true,
    defines: ["reflaxe_ruby_strict_examples", "reflaxe_ruby_rails"],
    steps: [
      { label: "first compile" },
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
        // `StaticStrings` reads these names without typing them. They are in the
        // package of the view, so no import says that the view depends on them.
        label: "use constants of the same package for an attribute name and an id",
        edit: (src) => {
          src.write("views/Names.hx", 'package views;\n\nclass Names {\n\tpublic static inline var hook = "data-badge";\n\tpublic static final id = "badge-one";\n}\n');
          src.replace("views/BadgeView.hx", '<span class="badge">', '<span id=${Names.id} ${Names.hook} class="badge">');
        },
      },
      {
        label: "change only the constants",
        edit: (src) => {
          src.replace("views/Names.hx", '"data-badge"', '"data-badge-two"');
          src.replace("views/Names.hx", '"badge-one"', '"badge-two"');
        },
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
        // The next steps use the class from the memory of the server, where
        // Haxe has already changed its package and its name.
        label: "put the controller in a Rails namespace with @:native",
        edit: (src) => src.replace("controllers/TagsController.hx", "@:railsController\n", "@:railsController\n@:native(\"Office::TagsController\")\n"),
        expectFiles: ["app/controllers/office/tags_controller.rb"],
        expectNoFiles: ["app/controllers/tags_controller.rb"],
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
        expectNoFiles: ["app/controllers/office/tags_controller.rb"],
      },
      {
        label: "delete a model",
        edit: (src) => {
          src.remove("models/Tag.hx");
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "views.NoteView"]));
        },
        expectNoFiles: ["app/models/tag.rb"],
      },
      {
        // The server must not keep the model as a part of the migration.
        label: "add a migration with a model that the app does not use",
        edit: (src) => {
          src.write("models/Audit.hx", "package models;\n\n@:railsModel(\"audits\")\nclass Audit extends rails.active_record.Base<Audit> {\n\t@:railsColumn\n\tpublic var code:String;\n}\n");
          src.write("migrations/CreateAudits.hx", "package migrations;\n\n@:railsMigration({timestamp: \"20260101000000\", models: [\"models.Audit\"]})\nclass CreateAudits extends rails.migration.Migration {}\n");
          src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "views.NoteView", "migrations.CreateAudits"]));
        },
        expectFiles: ["db/migrate/20260101000000_create_audits.rb"],
        expectNoFiles: ["app/models/audit.rb"],
      },
      {
        label: "edit the model of the migration",
        edit: (src) => src.replace("models/Audit.hx", "public var code:String;", "public var code:String;\n\n\t@:railsColumn\n\tpublic var note:String;"),
        expectNoFiles: ["app/models/audit.rb"],
      },
      {
        label: "edit another file",
        edit: (src) => src.write("Main.hx", railsMain(["controllers.NotesController", "models.Note", "migrations.CreateAudits"])),
        expectNoFiles: ["app/models/audit.rb"],
      },
    ],
  },
  {
    name: "cli",
    fixture: join(root, "examples", "rubyhx_cli"),
    skip: ["out", "README.md", "build.hxml"],
    steps: [
      { label: "first compile", run: { args: ["__missing__.txt"], status: 66 } },
      {
        // The review reproduced the dropped requires with exactly this kind of edit.
        label: "edit a method body",
        edit: (src) => src.insertInto("ReportCli.hx", "run", 'Sys.println("warm probe in run");'),
        run: { args: ["__missing__.txt"], status: 66 },
      },
      {
        label: "edit a second file",
        edit: (src) => src.insertInto("Main.hx", "main", 'Sys.println("warm probe in main");'),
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
    entry: todoappSourcesArgs,
    defines: ["reflaxe_ruby_rails"],
    steps: [
      { label: "first compile" },
      {
        label: "edit a controller body",
        edit: (src) => src.insertInto("controllers/TodosController.hx", "index", 'Sys.println("warm probe in index");'),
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
        },
        expectFiles: ["app/views/todos/_warm_probe.html.erb"],
      },
      {
        label: "delete the view",
        edit: (src) => {
          src.remove("views/WarmProbeView.hx");
        },
        expectNoFiles: ["app/views/todos/_warm_probe.html.erb"],
      },
    ],
  },
  {
    // The browser code of the dogfood app. Genes writes one module for each Haxe
    // module and keeps marks on the types that a server holds, so a warm
    // compile skipped every module that was not typed again
    // (`reflaxe.js.GenesServerPolicy`).
    name: "client",
    fixture: join(root, "examples", "todoapp_rails", "src"),
    skip: ["e2e", "assets"],
    client: join(root, "examples", "todoapp_rails", "build-client.hxml"),
    steps: [
      { label: "first compile", expectFiles: [clientEntry, `${clientEntry}.map`, "client/TodoClient.js", "client/TodoClient.js.map"] },
      { label: "no edit", sameOutput: true },
      { label: "edit a function body", edit: (src) => src.insertInto("client/TodoClient.hx", "boot", clientCall('"warm"')) },
      { label: "undo the edit", edit: (src) => src.replace("client/TodoClient.hx", `\n\t\t${clientCall('"warm"')}`, "") },
      {
        label: "make a type error",
        edit: (src) => src.insertInto("client/TodoClient.hx", "boot", 'var wrong:Int = "text";'),
        expectError: /TodoClient\.hx:\d+: .*String should be Int/,
      },
      { label: "correct the type error", sameOutput: true, edit: (src) => src.replace("client/TodoClient.hx", '\n\t\tvar wrong:Int = "text";', "") },
      {
        label: "add a module",
        edit: (src) => {
          src.write("client/ClientProbe.hx", clientProbe("ClientProbe"));
          src.insertInto("client/TodoClient.hx", "boot", clientCall("ClientProbe.label()"));
        },
        expectFiles: ["client/ClientProbe.js"],
      },
      {
        // The next step edits another file, so it must print this warning again.
        label: "make a warning of the typer in that module",
        edit: (src) => src.replace("client/ClientProbe.hx", 'return "probe";', 'return switch (1) {\n\t\t\tcase 1: "probe";\n\t\t\tcase 1: "never";\n\t\t\tcase _: "other";\n\t\t}'),
        expectWarning: /WUnusedPattern/,
      },
      {
        // `ClientProbe.hx` does not change, but its module gets a function.
        label: "call a function that dead code elimination removed",
        edit: (src) => src.replace("client/TodoClient.hx", clientCall("ClientProbe.label()"), clientCall("ClientProbe.label() + ClientProbe.unused()")),
      },
      { label: "edit a module that both targets read", edit: (src) => src.replace("shared/TodoHooks.hx", '"railshx.todo.just_added"', '"railshx.todo.added"') },
      { label: "add an export", edit: (src) => src.replace("client/ClientProbe.hx", "class ClientProbe", '@:expose("WarmProbe") class ClientProbe') },
      { label: "remove the export", edit: (src) => src.replace("client/ClientProbe.hx", '@:expose("WarmProbe") ', "") },
      {
        label: "rename a type and its module",
        edit: (src) => {
          src.remove("client/ClientProbe.hx");
          src.write("client/RenamedProbe.hx", clientProbe("RenamedProbe"));
          src.replace("client/TodoClient.hx", clientCall("ClientProbe.label() + ClientProbe.unused()"), clientCall("RenamedProbe.label()"));
        },
        expectFiles: ["client/RenamedProbe.js"],
        expectNoFiles: ["client/ClientProbe.js"],
      },
      { label: "write type declarations", defines: ["dts"], expectFiles: ["client/TodoClient.d.ts"] },
      { label: "edit a function signature with type declarations", defines: ["dts"], edit: (src) => src.replace("client/RenamedProbe.hx", "label()", "label(?suffix:String)") },
      {
        label: "delete a module",
        edit: (src) => {
          src.remove("client/RenamedProbe.hx");
          src.replace("client/TodoClient.hx", `\n\t\t${clientCall("RenamedProbe.label()")}`, "");
        },
        expectNoFiles: ["client/RenamedProbe.js", "client/TodoClient.d.ts"],
      },
      // Genes keeps the extension of the last output file and writes it into the
      // dynamic imports of the next compile.
      { label: "change the extension of the entry file", entry: "_todo_client_tmp.mjs", expectFiles: ["client/TodoClient.mjs"] },
      {
        label: "add a dynamic import after that",
        entry: "_todo_client_tmp.mjs",
        edit: (src) => {
          src.write("client/ClientProbe.hx", clientProbe("ClientProbe"));
          src.insertInto("client/TodoClient.hx", "boot", dynamicImportCall);
        },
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
  // Each scenario has its own server, so that no scenario depends on what
  // another one left there. They run at the same time to keep the gate short.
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

// Returns the number of steps whose warm result differs from a fresh compile.
async function runScenario(scenario, { defines, work, report }) {
  const projects = new Map();
  const projectOf = (name = "main") => {
    if (!projects.has(name)) projects.set(name, createProject(scenario, name, join(work, name)));
    return projects.get(name);
  };
  const { server, port } = await startOwnServer();
  const connect = ["--connect", String(port)];
  let differing = 0;

  try {
    for (const [index, step] of scenario.steps.entries()) {
      const label = `${scenario.name} ${index}: ${step.label}`;
      const project = projectOf(step.project);
      const warmOut = join(project.dir, step.out ?? project.out);
      step.edit?.(project.editor);
      if (scenario.client) {
        // As the todoapp watcher does, because Genes deletes no stale files.
        rmSync(warmOut, { force: true, recursive: true });
      }
      const before = readTree(warmOut);
      const problems = [];
      for (const request of step.display ?? []) {
        problems.push(...(await displayProblems(scenario, project, step, request, warmOut, connect, defines)));
      }
      const [warm, fresh] = await Promise.all([
        compile(scenario, project, step, warmOut, connect, defines),
        freshCompile(scenario, project, step, index, defines),
      ]);
      if (timings && report) {
        console.log(`[warm-server-parity] ${label}: warm ${warm.ms}ms, fresh ${fresh.reused ? "reused" : `${fresh.ms}ms`}`);
      }
      checkFreshCompile(label, step, project, fresh);

      if (fresh.status !== 0) {
        if (warm.status === 0) {
          problems.push(`a fresh compile fails with ${step.expectError}, but the warm compile passed`);
        } else {
          // A compile that stops with an error writes nothing, so the output
          // of the last good compile must still be there, complete.
          problems.push(...compareTrees(readTree(warmOut), before, "the output before the failed compile"));
        }
      } else if (warm.status !== 0) {
        problems.push(`the warm compile failed:\n${warm.stdout}${warm.stderr}`);
      } else {
        // `haxe --connect` exits with 0 when the server closes the connection
        // before it sends a result, for example when the server is killed in
        // the middle of the compile. That is a broken run, not a parity
        // difference, so it must not count as one (the negative control
        // expects a difference).
        requireOutputRoot(`${label}: the warm compile through port ${port} (${describeServer(server)})`, scenario, step, warmOut, warm);
        problems.push(...compareTrees(readTree(warmOut), fresh.tree, "a fresh compile"));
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
      if (warm.status !== fresh.status) {
        problems.push(`the warm compile exited with ${warm.status}, a fresh compile with ${fresh.status}`);
      } else {
        // Reflaxe reports a compile that found its output complete. The fresh
        // compile starts without output, so it never does.
        const upToDate = !scenario.client && fresh.status === 0 && compareTrees(before, fresh.tree, "").length === 0;
        const expected = fresh.diagnostics + (upToDate ? "No files updated.\n" : "");
        const comparable = (text) => (step.anyOrder ? text.split("\n").sort().join("\n") : text);
        if (comparable(warm.diagnostics) !== comparable(expected)) {
          problems.push(`different diagnostics:\nwarm:\n${warm.diagnostics}\nfresh:\n${expected}`);
        }
      }

      if (problems.length > 0) {
        differing += 1;
        if (report) {
          console.error(`[warm-server-parity] ${label}: warm result differs from a fresh compile:`);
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
        // Continue from the expected output so that one failure does not hide the next step.
        writeTree(warmOut, fresh.tree ?? before);
      } else if (report) {
        console.log(`[warm-server-parity] ${label}: ${fresh.status === 0 ? "same as" : "fails like"} a fresh compile`);
      }
    }
  } finally {
    stopServer(server);
  }
  return differing;
}

// One source tree and its long-lived output. With `hxml` the project is a
// directory with its own `build.hxml`, relative paths and a Haxelib repository,
// as a user has it; otherwise it compiles from the repository root.
function createProject(scenario, name, dir) {
  const fixture = scenario.fixture;
  const skips = scenario.skip ?? [];
  const src = join(dir, "src");
  cpSync(fixture, src, { recursive: true, filter: (path) => !skips.includes(relative(fixture, path)) });
  touchTree(src);
  if (scenario.hxml) {
    // The files that `haxelib newrepo` and `haxelib dev reflaxe.ruby ROOT`
    // write, and a lix scope that hands `-lib` to Haxelib. Plain Haxe reads
    // the repository and has no use for `.haxerc`.
    const library = join(dir, ".haxelib", "reflaxe,ruby");
    mkdirSync(library, { recursive: true });
    writeFileSync(join(library, ".dev"), root);
    const { version } = JSON.parse(readFileSync(join(root, ".haxerc"), "utf8"));
    writeFileSync(join(dir, ".haxerc"), `${JSON.stringify({ version, resolveLibs: "haxelib" })}\n`);
  }
  return { name, dir, src, editor: sourceEditor(src), out: scenario.hxml || scenario.inProject ? join("out", "ruby") : "warm", lastTree: null };
}

// The map to the Haxe lines of a Rails build. The manifest does not own it, and
// it names the source files, so two copies of one source have different maps.
const sourceMap = join("tmp", "hxruby", "source_map.json");

const freshResults = new Map();

// The reference result. Two steps with the same sources and the same options
// have the same reference, for example after an edit is undone, so it is
// compiled once. The negative control shares the references of its scenario:
// its define changes nothing in a fresh compile.
async function freshCompile(scenario, project, step, index, defines) {
  const options = defines.filter((define) => define !== unsafePartialGenerationDefine);
  const hash = createHash("sha256").update(JSON.stringify([Boolean(scenario.hxml), scenario.rails ? project.src : null, compileOptions(scenario, step, options)]));
  for (const [path, content] of readTree(project.src)) {
    hash.update(`\0${path}\0${content.length}\0`).update(content);
  }
  const key = hash.digest("hex");
  const known = freshResults.get(key);
  if (known) return { ...(await known), reused: true };
  const running = (async () => {
    const out = join(project.dir, `cold_${index}`);
    const result = await compile(scenario, project, step, out, [], options);
    if (result.status === 0) {
      requireOutputRoot(`${scenario.name} ${index}: the fresh compile`, scenario, step, out, result);
    }
    const tree = readTree(out);
    rmSync(out, { force: true, recursive: true });
    return { ...result, tree };
  })();
  freshResults.set(key, running);
  return running;
}

// A step that does not do what its label says proves nothing.
function checkFreshCompile(label, step, project, fresh) {
  const output = `${fresh.stdout}${fresh.stderr}`;
  const wrong = (reason) => new Error(`${label}: ${reason}, so the step itself is wrong.\n${output}`);
  if (step.expectError) {
    if (fresh.status === 0 || !step.expectError.test(output)) throw wrong(`the fresh compile did not fail with ${step.expectError}`);
    if (fresh.tree.size > 0) throw wrong("the fresh compile failed but wrote output");
    return;
  }
  if (fresh.status !== 0) throw wrong("the fresh compile failed");
  for (const warning of [step.expectWarning ?? []].flat()) {
    if (!warning.test(output)) throw wrong(`the fresh compile did not print ${warning}`);
  }
  const changed = project.lastTree == null || compareTrees(project.lastTree, fresh.tree, "").length > 0;
  if (changed === Boolean(step.sameOutput)) {
    throw wrong(changed ? "the generated output changed" : "the generated output is the same as after the last good step");
  }
  project.lastTree = fresh.tree;
}

// Stops the run when a compile that reported success left no output tree.
function requireOutputRoot(what, scenario, step, out, result) {
  const proof = scenario.client ? step.entry ?? clientEntry : "_GeneratedFiles.json";
  if (existsSync(join(out, proof))) return;
  const state = existsSync(out) ? `has no ${proof}` : "does not exist";
  throw new Error(
    `${what} exited with ${result.status}, but its output root ${out} ${state}. ` +
      `The compile did not run to the end; no trees were compared.\n${result.stdout}${result.stderr}`,
  );
}

// What a compile depends on besides the sources and the output directory.
function compileOptions(scenario, step, defines) {
  return {
    defines: [...(scenario.defines ?? []), ...(step.defines ?? []), ...defines],
    classPaths: step.classPaths ?? ["src"],
    ...(scenario.client ? { entry: step.entry ?? clientEntry } : {}),
  };
}

function compileArgs(scenario, project, step, out, defines) {
  const options = compileOptions(scenario, step, defines);
  const path = (value) => (scenario.hxml ? relative(project.dir, value) : value);
  if (scenario.client) {
    return clientArgs(scenario, project, out, options);
  }
  return [
    ["-D", `ruby_output=${path(out)}`],
    ["-D", "reflaxe_runtime"],
    ...options.defines.map((define) => ["-D", define]),
    ...(scenario.hxml ? [["-lib", "reflaxe.ruby"]] : [["-cp", join(root, "src")]]),
    ...options.classPaths.map((classPath) => ["-cp", path(join(project.dir, classPath))]),
    ...(scenario.hxml
      ? []
      : [
          ["-cp", reflaxeSrc],
          ["--macro", "reflaxe.ruby.CompilerBootstrap.Start()"],
          ["--macro", "reflaxe.ruby.CompilerInit.Start()"],
        ]),
    ...(scenario.entry ? [scenario.entry(join(project.dir, "src"))] : [["-main", "Main"]]),
  ];
}

// The real client build with the source copy and the output directory of this
// gate, so that a change of `build-client.hxml` is tested here too.
function clientArgs(scenario, project, out, options) {
  const lines = readFileSync(scenario.client, "utf8").split("\n").filter((line) => line.trim() !== "" && !line.startsWith("#"));
  const values = { "-cp": relative(root, project.src), "-js": relative(root, join(out, options.entry)) };
  for (const flag of Object.keys(values)) {
    if (lines.filter((line) => line.startsWith(`${flag} `)).length !== 1) throw new Error(`${scenario.client} must have one ${flag} line.`);
  }
  const args = lines.map((line) => {
    const [flag, ...rest] = line.split(" ");
    return rest.length === 0 ? [flag] : [flag, values[flag] ?? rest.join(" ")];
  });
  return [...args, ...options.defines.map((define) => ["-D", define])];
}

async function compile(scenario, project, step, out, serverArgs, defines, extraArgs = []) {
  let args = compileArgs(scenario, project, step, out, defines);
  if (scenario.hxml) {
    const hxml = serverArgs.length > 0 ? "build.hxml" : "fresh.hxml";
    writeFileSync(join(project.dir, hxml), args.map((pair) => `${pair.join(" ")}\n`).join(""));
    args = [hxml];
  }
  const cwd = scenario.hxml || scenario.inProject ? project.dir : root;
  const started = Date.now();
  const result = await spawnBounded("haxe", [...serverArgs, ...args.flat(), ...extraArgs], { cwd });
  // Both compiles must print the same text. Only the paths of the output
  // directory and of the source copy may differ.
  let diagnostics = `${result.stderr}${result.stdout}`;
  for (const [dir, name] of [[out, "<output>"], [project.dir, "<project>"]]) {
    for (const spelling of [dir, relative(cwd, dir)]) {
      if (spelling !== "") diagnostics = diagnostics.replaceAll(spelling, name);
    }
  }
  return { ...result, diagnostics, ms: Date.now() - started };
}

// Sends one request of an editor. It must answer, and it must not touch the
// output. The compile of the same step then shows that the request left the
// server in a good state. Fields of a request:
// - method: `display/completion` when absent.
// - file, contents: the file, and the unsaved buffer made from its saved text.
// - after, or at: the cursor is after the text `after`, or at the `|` in `at`.
// - expect: the pattern of the answer.
// - covers: the text at the first range of the answer.
// - server: false sends the request to a compiler without a server.
async function displayProblems(scenario, project, step, request, warmOut, connect, defines) {
  const file = join(project.src, request.file);
  const contents = request.contents?.(readFileSync(file, "utf8")) ?? readFileSync(file, "utf8");
  const [before, after] = request.at?.split("|") ?? [request.after, ""];
  const at = contents.indexOf(before + after);
  if (at < 0) throw new Error(`${request.file} does not contain ${before + after}; the display request is wrong.`);
  const call = {
    jsonrpc: "2.0",
    id: 1,
    method: request.method ?? "display/completion",
    // Haxe counts characters, and JavaScript counts UTF-16 units.
    params: { file, contents, offset: [...contents.slice(0, at + before.length)].length, wasAutoTriggered: true },
  };
  const stamps = readStamps(warmOut);
  const result = await compile(scenario, project, step, warmOut, request.server === false ? [] : connect, defines, ["--display", JSON.stringify(call)]);
  const problems = [];
  const name = `the ${call.method} request in ${request.file}${request.at ? ` at ${request.at}` : ""}`;
  if (JSON.stringify(stamps) !== JSON.stringify(readStamps(warmOut))) {
    problems.push(`${name} wrote or deleted output`);
  }
  // An error answer can contain the expected text in a file name.
  if (/"error":/.test(result.stderr) || !request.expect.test(result.stderr)) {
    // An empty answer says nothing without the way that the process ended.
    const ending = `exit status ${result.status}, signal ${result.signal}, ${result.ms} ms`;
    problems.push(`${name} did not answer with ${request.expect} (${ending}):\n${result.stdout}${result.stderr}`.slice(0, 2000));
  } else if (request.covers != null) {
    const covered = coveredText(result.stderr, file, contents);
    if (covered !== request.covers) problems.push(`${name} answered for \`${covered}\`, not for \`${request.covers}\``);
  }
  return problems;
}

// The source text at the range of a hover answer, or of the first location of
// a definition answer. `file` has the unsaved text `contents`.
function coveredText(answer, file, contents) {
  const { result } = JSON.parse(answer.split("\n").find((line) => line.startsWith("{"))).result;
  const { range, file: target = file } = Array.isArray(result) ? result[0] : result;
  if (range.start.line !== range.end.line) return `lines ${range.start.line + 1} to ${range.end.line + 1}`;
  const line = (target === file ? contents : readFileSync(target, "utf8")).split("\n")[range.start.line];
  return [...line].slice(range.start.character, range.end.character).join("");
}

function replaceOnce(text, from, to) {
  if (!text.includes(from)) throw new Error(`the source does not contain ${from}; the edit is wrong.`);
  return text.replace(from, () => to);
}

function readStamps(dir) {
  return [...readTree(dir).keys()].map((path) => [path, statSync(join(dir, path)).mtimeMs]);
}

// Byte comparison of two output trees. Returns one line for each difference.
function compareTrees(warm, expected, expectedName) {
  const problems = [];
  for (const path of [...new Set([...warm.keys(), ...expected.keys()])].sort()) {
    if (!expected.has(path)) {
      // A pure Ruby compile leaves the map of an earlier Rails compile alone.
      if (path === sourceMap && !expected.has(join(".railshx", "routes.haxe.json"))) continue;
      problems.push(`stale file: ${path} (not in ${expectedName})`);
      continue;
    }
    if (!warm.has(path)) {
      problems.push(`missing file: ${path}`);
      continue;
    }
    const [warmBytes, expectedBytes] = [warm, expected].map((tree) => (path === "_GeneratedFiles.json" ? normalizedFileList(tree.get(path)) : tree.get(path)));
    if (!warmBytes.equals(expectedBytes)) {
      problems.push(`different content: ${path}${firstDifference(warmBytes, expectedBytes)}`);
    }
  }
  return problems;
}

// Relative path to bytes for each file. Empty when `dir` does not exist.
function readTree(dir) {
  const files = new Map();
  const walk = (current) => {
    for (const entry of readdirSync(current, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) {
      const path = join(current, entry.name);
      if (entry.isDirectory()) {
        walk(path);
      } else {
        files.set(relative(dir, path), readFileSync(path));
      }
    }
  };
  if (existsSync(dir)) walk(dir);
  return files;
}

function writeTree(dir, tree) {
  rmSync(dir, { force: true, recursive: true });
  for (const [path, content] of tree) {
    mkdirSync(dirname(join(dir, path)), { recursive: true });
    writeFileSync(join(dir, path), content);
  }
}

// Reflaxe counts builds of one output directory in `id`. The warm directory
// lives across steps and the fresh one does not, so the counter differs.
function normalizedFileList(content) {
  const data = JSON.parse(content.toString("utf8"));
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
  const onDisk = [...readTree(out).keys()].filter((path) => path !== "_GeneratedFiles.json" && path !== sourceMap && path !== join(".railshx", "manifest.json"));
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
    // Adds a statement at the start of a function. The examples change for
    // their own reasons, so an edit there names a function and no source line.
    insertInto(path, functionName, statement) {
      const before = readFileSync(join(src, path), "utf8");
      const head = new RegExp(`\\bfunction\\s+${functionName}\\b[^{;]*\\{`).exec(before);
      if (!head) {
        throw new Error(`${path} has no function ${functionName}; name another function in the scenario.`);
      }
      const at = head.index + head[0].length;
      writeFileSync(join(src, path), `${before.slice(0, at)}\n\t\t${statement}${before.slice(at)}`);
      stamp(join(src, path));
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

// The constructor rule of the Rails artifacts that Rails creates itself
// (RHX2029, haxe_ruby-5ef1.48): controllers, mailers, jobs, channels, and
// ActionCable connections.
//
// Why this module exists: Rails creates these objects with constructor
// arguments of its own, so RailsHx emits no `initialize` for them. Earlier
// releases dropped a Haxe constructor body, and the initial value of an
// instance variable, without a word, so that code never ran. Each kind's
// smoke (action-controller-params, action-mailer, active-job, action-cable)
// calls `expectArtifactConstructorRules` for its kinds, so the rule stays with
// the owner of each artifact. The fixtures differ only in the class shape, so
// they share this code.
//
// For each kind it compiles three small programs:
//   1. constructor code after `super()`: the compile fails with RHX2029 at the
//      line of that code, and the message names the Rails-native hook;
//   2. an instance variable with an initial value: RHX2029 at the variable;
//   3. a constructor that only calls `super()`: the compile succeeds, and the
//      Ruby file equals the file of the same class without a constructor (no
//      `initialize`), which is the output that earlier releases wrote.
// `npm run test:snapshots` owns the full text of the artifacts.

const { mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded, vendoredReflaxeSrc } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");

// The class shape of each kind: the lines around the members under test, the
// Ruby file, and a phrase of the hook that the message must name.
const kinds = {
  controller: {
    label: "controller",
    hook: "Move the code into a `before_action` callback",
    initialHook: "Assign the value in a `before_action` callback",
    open: (name) => ["@:railsController", `class ${name} extends rails.action_controller.Base {`, "\tstatic final lifecycle = [];"],
    members: ["\tpublic function index():Void {}"],
    output: (snake) => `app/controllers/${snake}.rb`,
  },
  mailer: {
    label: "mailer",
    // A mailer has typed callbacks since haxe_ruby-5ef1.49: the hint names MailerDsl.
    hook: "Move the code into a `before_action` callback: a private method that `static final lifecycle = { beforeAction(method); }` names (`import rails.macros.MailerDsl.*`)",
    initialHook: "Assign the value in a `before_action` callback: a private method that `static final lifecycle = { beforeAction(method); }` names",
    open: (name) => ["@:railsMailer", `class ${name} extends rails.action_mailer.Base {`],
    members: [],
    output: (snake) => `app/mailers/${snake}.rb`,
  },
  job: {
    label: "job",
    hook: "Move the code into `perform`",
    initialHook: "Assign the value in `perform`",
    open: (name) => ["@:railsJob", `class ${name} extends rails.active_job.Base {`],
    members: ["\tpublic function perform(id:Int):Void {}"],
    output: (snake) => `app/jobs/${snake}.rb`,
  },
  channel: {
    label: "channel",
    hook: "Move the code into `subscribed()`",
    initialHook: "Assign the value in `subscribed()`",
    preamble: ["typedef RoomParams = {", "\tvar room:String;", "}", ""],
    open: (name) => ["@:railsChannel", `class ${name} extends rails.action_cable.Channel<RoomParams, RoomParams> {`],
    members: ["\tpublic function subscribed():Void {}"],
    output: (snake) => `app/channels/${snake}.rb`,
  },
  connection: {
    label: "ActionCable connection",
    hook: "Move the code into `connect()`",
    initialHook: "Assign the value in `connect()`",
    preamble: ["import rails.action_cable.ConnectionIdentifier;", "import rails.macros.CableConnectionDsl.*;", "", "typedef CableUser = {", "\tvar id:Int;", "}", ""],
    open: (name) => [
      "@:railsCableConnection",
      `class ${name} extends rails.action_cable.Connection {`,
      '\tpublic static final currentUser:ConnectionIdentifier<CableUser> = ConnectionIdentifier.named("currentUser");',
      "\tstatic final identifiers = {",
      "\t\tidentifiedBy(currentUser);",
      "\t};",
    ],
    members: ["\tpublic function connect():Void {}"],
    // RailsHx supports one cable connection, at Rails' conventional path.
    output: () => "app/channels/application_cable/connection.rb",
    single: true,
  },
};

function expectArtifactConstructorRules(kindName, { workRoot, label }) {
  const kind = kinds[kindName];
  if (!kind) {
    fail(`${label}: unknown artifact kind ${kindName}`);
  }
  const base = `Ctor${kindName[0].toUpperCase()}${kindName.slice(1)}`;
  const dir = join(workRoot, `constructor_rules_${kindName}`);
  rmSync(dir, { force: true, recursive: true });

  // 1. Constructor code: Haxe keeps it, Ruby never ran it.
  const codeName = `${base}Code`;
  const codeLines = source(kind, codeName, ["\tpublic function new() {", "\t\tsuper();", '\t\ttrace("never runs");', "\t}"]);
  expectFailure(label, dir, codeName, codeLines, lineOf(codeLines, 'trace("never runs")'), [
    `[RHX2029] The constructor of ${kind.label} ${codeName} has code of its own, which never runs.`,
    kind.hook,
  ]);

  // 2. An initial value is a constructor assignment that Haxe adds: never set either.
  const initialName = `${base}Initial`;
  const initialLines = source(kind, initialName, ['\tvar greeting:String = "hello";']);
  expectFailure(label, dir, initialName, initialLines, lineOf(initialLines, "var greeting"), [
    `[RHX2029] Instance variable ${initialName}.greeting of a ${kind.label} has an initial value that is never set.`,
    kind.initialHook,
  ]);

  // 3. A constructor that only calls super is what Haxe adds itself; output unchanged.
  const acceptedName = `${base}Accepted`;
  const accepted = compile(dir, acceptedName, source(kind, acceptedName, ["\tpublic function new() {", "\t\tsuper();", "\t}"]));
  if (accepted.status !== 0) {
    process.stdout.write(accepted.output);
    fail(`${label}: a ${kind.label} constructor that only calls super must keep compiling.`);
  }
  const plainName = `${base}Plain`;
  const plain = compile(dir, plainName, source(kind, plainName, []));
  if (plain.status !== 0) {
    process.stdout.write(plain.output);
    fail(`${label}: a ${kind.label} without a constructor must compile.`);
  }
  const acceptedRuby = readFileSync(join(accepted.outputDir, kind.output(snakeCase(acceptedName))), "utf8");
  const plainRuby = readFileSync(join(plain.outputDir, kind.output(snakeCase(plainName))), "utf8");
  if (acceptedRuby.includes("def initialize") || acceptedRuby.split(acceptedName).join(plainName) !== plainRuby) {
    process.stdout.write(`${acceptedRuby}\n---\n${plainRuby}`);
    fail(`${label}: a ${kind.label} constructor that only calls super must emit no initialize and keep the output of a class without one.`);
  }
}

function source(kind, name, memberLines) {
  return [
    ...(kind.preamble ?? []),
    ...kind.open(name),
    ...memberLines,
    ...kind.members,
    "}",
    "",
  ];
}

function lineOf(lines, text) {
  const index = lines.findIndex((line) => line.includes(text));
  if (index < 0) {
    throw new Error(`fixture has no line with ${text}`);
  }
  return index + 1;
}

function expectFailure(label, dir, name, lines, line, expected) {
  const result = compile(dir, name, lines);
  const location = `${name}.hx:${line}:`;
  const reported = result.output.split("\n").some((outputLine) => outputLine.includes(location) && expected.every((text) => outputLine.includes(text)));
  if (result.status === 0 || !reported) {
    process.stdout.write(result.output);
    fail(`${label}: ${name} did not fail with ${expected.join(" / ")} at ${location}`);
  }
}

function compile(dir, name, lines) {
  const sourceDir = join(dir, name);
  const outputDir = join(dir, `${name}_out`);
  mkdirSync(sourceDir, { recursive: true });
  // The artifact has its own file, so the reported location names it, and
  // a separate main class, so the artifact has no `main` of its own.
  writeFileSync(join(sourceDir, `${name}.hx`), lines.join("\n"));
  writeFileSync(join(sourceDir, `${name}Main.hx`), [
    `class ${name}Main {`,
    "\tstatic function main():Void {",
    `\t\tvar artifact:Class<${name}> = null;`,
    "\t}",
    "}",
    "",
  ].join("\n"));
  const result = spawnSyncBounded("haxe", [
    "-cp", sourceDir,
    "-cp", join(root, "std"),
    "-cp", join(root, "src"),
    "-cp", vendoredReflaxeSrc,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_rails",
    "-D", `ruby_output=${outputDir}`,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", `${name}Main`,
  ], { cwd: root, encoding: "utf8" });
  return { status: result.status, output: `${result.stdout ?? ""}\n${result.stderr ?? ""}`, outputDir };
}

function snakeCase(name) {
  return name.replace(/([a-z0-9])([A-Z])/g, "$1_$2").toLowerCase();
}

function fail(message) {
  console.error(message);
  process.exit(1);
}

module.exports = { expectArtifactConstructorRules };

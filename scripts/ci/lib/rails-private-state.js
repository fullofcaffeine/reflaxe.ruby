// The private Haxe instance variables of the Rails artifacts that Rails
// creates (haxe_ruby-fj0j.43): channels, cable connections, controllers, jobs,
// and mailers.
//
// Why this module exists: the compiler declares each instance variable with
// `attr_accessor`, so earlier releases gave a private Haxe variable a public
// reader and writer. Rails runs the public methods of a channel, a controller,
// or a mailer by name: a client `perform("count=", ...)` replaced channel
// state with its own data, and `action_methods` listed both accessors. These
// three kinds now declare the accessors of private variables below `private`.
// Jobs and cable connections keep their public accessors by default (no Rails
// dispatch by name, and Ruby callers may use them in 1.x); under
// `-D reflaxe_ruby_private_members` they follow the same rule.
//
// The fixture `test/fixtures/rails_private_state` has one artifact of each kind
// with a private variable. `npm run test:snapshots` owns the Ruby text of both
// compiles; each lane that owns a kind (action-cable, action-controller-params,
// action-mailer, active-job) compiles the fixture with this module, copies its
// artifact into the lane's Rails runtime app, and runs a Rails test there that
// proves the accessors are not actions (or, for a job or a connection by
// default, that they are unchanged) and that the variable still works on
// `self` and on another object.
//
// The fixture's `Main` would clash with each example's `Main` on one class
// path, so the fixture compiles alone, with the defines of its snapshot case.
//
// A public variable with a public writer stays public, because the user
// declared it so and earlier releases emitted it the same way. For a
// controller, mailer, or channel its writer is an action, so the compiler
// warns (RHX2033); `expectPublicWriterRule` pins the warning, the unchanged
// public accessor, and the error under the strict define.

const { copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");
const { spawnSyncBounded, vendoredReflaxeSrc } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");
const sourceDir = join(root, "test", "fixtures", "rails_private_state", "src_haxe");

// The Ruby files of each kind, relative to the compile output.
const artifactFiles = {
  channel: ["app/channels/tally_channel.rb"],
  // RailsHx emits every cable connection as ApplicationCable::Connection, the
  // constant of the lane's example connection, so the lane copies this file
  // outside `app/` and its test loads it into a module of its own.
  connection: ["app/channels/application_cable/connection.rb"],
  controller: ["app/controllers/tally_controller.rb"],
  job: ["app/jobs/tally_job.rb"],
  mailer: ["app/mailers/tally_mailer.rb", "app/views/mailers/tally_mailer/receipt.html.erb"],
};

// Compiles the fixture into `outputDir` with the extra `defines` (the opt-in
// lanes pass `reflaxe_ruby_private_members`); exits the lane with the compiler
// output when the compile fails, or when it warns about a public writer: the
// public variable of the fixture has a private writer (`(default, null)`).
function compilePrivateStateFixture(outputDir, label, defines = []) {
  const result = compile(sourceDir, "Main", outputDir, defines);
  if (result.status !== 0 || result.output.includes("[RHX2033]")) {
    process.stdout.write(result.output);
    fail(label, "the rails_private_state fixture did not compile without an RHX2033 warning.");
  }
}

// The class shape of each kind whose public methods Rails runs by name.
const publicWriterKinds = {
  controller: {
    label: "controller",
    lines: (name) => ["@:railsController", `class ${name} extends rails.action_controller.Base {`, "\tstatic final lifecycle = [];", "\tpublic var label:String;", "\tpublic function index():Void {}", "}"],
    output: (snake) => `app/controllers/${snake}.rb`,
  },
  mailer: {
    label: "mailer",
    lines: (name) => ["@:railsMailer", `class ${name} extends rails.action_mailer.Base {`, "\tpublic var label:String;", "}"],
    output: (snake) => `app/mailers/${snake}.rb`,
  },
  channel: {
    label: "channel",
    lines: (name) => [
      "typedef RoomParams = {",
      "\tvar room:String;",
      "}",
      "@:railsChannel",
      `class ${name} extends rails.action_cable.Channel<RoomParams, RoomParams> {`,
      "\tpublic var label:String;",
      "\tpublic function subscribed():Void {}",
      "}",
    ],
    output: (snake) => `app/channels/${snake}.rb`,
  },
};

// RHX2033: a public variable `label` of a controller, mailer, or channel
// compiles with a warning at its line, keeps its public `attr_accessor`, and
// fails to compile under -D reflaxe_ruby_strict_public_artifact_variables.
function expectPublicWriterRule(kindName, { workRoot, label }) {
  const kind = publicWriterKinds[kindName];
  const name = `PublicWriter${kindName[0].toUpperCase()}${kindName.slice(1)}`;
  const dir = join(workRoot, `public_writer_${kindName}`);
  rmSync(dir, { force: true, recursive: true });
  const lines = kind.lines(name);
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, `${name}.hx`), `${lines.join("\n")}\n`);
  writeFileSync(join(dir, `${name}Main.hx`), `class ${name}Main {\n\tstatic function main():Void {\n\t\tvar artifact:Class<${name}> = null;\n\t}\n}\n`);
  const location = `${name}.hx:${lines.findIndex((line) => line.includes("public var label")) + 1}:`;
  const expected = `[RHX2033] Instance variable ${name}.label of a ${kind.label} is public and has the public writer \`label=\`.`;
  const reported = (output) => output.split("\n").some((line) => line.includes(location) && line.includes(expected));

  const warned = compile(dir, `${name}Main`, join(dir, "out"), []);
  if (warned.status !== 0 || !reported(warned.output) || !warned.output.includes("Define reflaxe_ruby_strict_public_artifact_variables")) {
    process.stdout.write(warned.output);
    fail(label, `a public variable of a ${kind.label} must compile with the RHX2033 warning at ${location}`);
  }
  const ruby = readFileSync(join(dir, "out", kind.output(snakeCase(name))), "utf8");
  const privateAt = ruby.indexOf("\n  private\n");
  const accessorAt = ruby.indexOf("\n  attr_accessor :label\n");
  if (accessorAt < 0 || (privateAt >= 0 && privateAt < accessorAt)) {
    process.stdout.write(ruby);
    fail(label, `a public variable of a ${kind.label} must keep its public attr_accessor (1.x).`);
  }
  const strict = compile(dir, `${name}Main`, join(dir, "strict_out"), ["reflaxe_ruby_strict_public_artifact_variables"]);
  if (strict.status === 0 || !reported(strict.output)) {
    process.stdout.write(strict.output);
    fail(label, `-D reflaxe_ruby_strict_public_artifact_variables must make RHX2033 an error at ${location}`);
  }
}

function compile(classPath, main, outputDir, defines) {
  rmSync(outputDir, { force: true, recursive: true });
  const result = spawnSyncBounded("haxe", [
    "-D", `ruby_output=${outputDir}`,
    "-D", "reflaxe_runtime",
    "-D", "reflaxe_ruby_strict_examples",
    "-D", "reflaxe_ruby_rails",
    ...defines.flatMap((define) => ["-D", define]),
    "-cp", join(root, "src"),
    "-cp", classPath,
    "-cp", vendoredReflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", main,
  ], { cwd: root, encoding: "utf8" });
  return { status: result.status, output: `${result.stdout ?? ""}\n${result.stderr ?? ""}` };
}

function snakeCase(name) {
  return name.replace(/([a-z0-9])([A-Z])/g, "$1_$2").toLowerCase();
}

function fail(label, message) {
  console.error(`[${label}] ERROR: ${message}`);
  process.exit(1);
}

// Copies the files of `kind` from the compile output to `appDir`. `target`
// maps a file to another path in the app (the connection's support copy).
function copyPrivateStateArtifacts(kind, outputDir, appDir, target = (file) => file) {
  for (const file of artifactFiles[kind]) {
    const destination = join(appDir, target(file));
    mkdirSync(dirname(destination), { recursive: true });
    copyFileSync(join(outputDir, file), destination);
  }
}

module.exports = { compilePrivateStateFixture, copyPrivateStateArtifacts, expectPublicWriterRule };

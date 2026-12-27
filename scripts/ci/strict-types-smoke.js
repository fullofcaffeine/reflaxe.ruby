#!/usr/bin/env node
// Checks `-D reflaxe_ruby_strict_types` (std/reflaxe/macros/StrictTypes.hx).
//
// The fixture says on each line which error it expects, so this smoke fails for
// a missing error, for an error at another place, and for an error on code of a
// library or a macro. A snapshot cannot own this: the output is a diagnostic.

const { mkdirSync, readFileSync, rmSync } = require("node:fs");
const { join, relative, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixture = join(root, "test", "fixtures", "strict_types");
const output = join(root, "test", ".generated", "strict_types");
const strict = ["-D", "reflaxe_ruby_strict_types"];
const targets = {
  ruby: (source, main) => [
    ...["-D", `ruby_output=${join(output, "ruby")}`, "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails"],
    ...["-cp", join(root, "src"), "-cp", join(fixture, source), "-cp", join(fixture, "vendor"), "-cp", reflaxeCandidates[0]],
    ...["--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()", "-main", main],
  ],
  client: (source, main) => [
    ...["-lib", "railshx.client", "-cp", join(fixture, source), "-cp", join(fixture, "vendor")],
    ...["-main", main, "-js", join(output, "client.js")],
  ],
};

rmSync(output, { force: true, recursive: true });
mkdirSync(output, { recursive: true });

for (const [target, args] of Object.entries(targets)) {
  // Without the define the same code compiles, with no word about it.
  const off = haxe(args("src_haxe", "Main"));
  if (off.status !== 0 || off.text.includes("RHX2048")) fail(`${target}: the fixture must compile without the define.`, off.text);
  expectErrors(target, args("src_haxe", "Main"), "src_haxe", ["Main.hx"]);
}
expectErrors("ruby view", targets.ruby("src_haxe", "views.LooseView"), "src_haxe", ["views/LooseView.hx"]);
expectErrors("client only", targets.client("src_client", "Client"), "src_client", ["Client.hx"]);
console.log("[strict-types] OK");

function expectErrors(name, args, source, files) {
  const result = haxe([...args, ...strict]);
  if (result.status === 0) fail(`${name}: the compile must fail.`, result.text);
  const expected = files.flatMap((file) => expectations(join(fixture, source, file)));
  const reported = [...result.text.matchAll(/^(.+?):(\d+): .*?\[RHX2048\] (.*)$/gm)].map(([, file, line, message]) => ({
    place: `${relative(root, resolve(root, file))}:${line}`,
    message,
  }));
  const problems = [];
  for (const { place, text } of expected) {
    const index = reported.findIndex((error) => error.place === place && error.message.includes(text));
    if (index < 0) problems.push(`missing at ${place}: ${text}`);
    else reported.splice(index, 1);
  }
  problems.push(...reported.map(({ place, message }) => `not expected at ${place}: ${message}`));
  if (expected.length === 0) problems.push("the fixture expects no error");
  if (problems.length > 0) fail(`${name}:\n  ${problems.join("\n  ")}`, result.text);
}

function expectations(path) {
  return readFileSync(path, "utf8")
    .split("\n")
    .flatMap((line, index) => line.split("// error: ").slice(1).map((text) => ({ place: `${relative(root, path)}:${index + 1}`, text: text.trim() })));
}

function haxe(args) {
  const result = spawnSync("haxe", args, { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  return { status: result.status, text: `${result.stdout}\n${result.stderr}` };
}

function fail(message, output) {
  console.error(`[strict-types] ERROR: ${message}`);
  console.error(output);
  process.exit(1);
}

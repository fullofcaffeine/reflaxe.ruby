// Compile-fail ("negative") fixtures that an example keeps in its `negative/`
// directory.
//
// Why this module exists: an example's header and README claim that the typed
// layer rejects a mistake at compile time that plain Ruby or Rails would find
// only at run time, or never. A snapshot cannot show a compile error, so each
// such claim is a committed fixture that makes the mistake and names the error
// in one header line:
//
//   // Expected compile error: Object requires field name
//
// `checkNegativeFixtures` compiles every `*.hx` file of the directory as its own
// program, requires the compile to fail, and requires a diagnostic line that
// names the fixture's own file and contains the expected text. The file check
// keeps an unrelated error elsewhere (for example in the example itself) from
// satisfying the fixture. The text is written once, in the fixture, so the
// README claim, the fixture and the check cannot drift apart.
//
// Contract: each fixture is `negative/<Name>.hx` with `package negative;` and a
// class `<Name>` that has a `main`. `compile(mainClass, outputDir)` runs one
// compile with the example directory on the class path and returns the
// `spawnSync` result; this module never runs Ruby. The function stops the
// process with a non-zero status and a message on the first failed fixture.

const { existsSync, readdirSync, readFileSync, rmSync } = require("node:fs");
const { basename, join } = require("node:path");

const expectedPrefix = "// Expected compile error:";

function checkNegativeFixtures({ label, fixtureDir, outputRoot, compile }) {
  if (!existsSync(fixtureDir)) {
    fail(`${label}: negative fixture directory is missing: ${fixtureDir}`);
  }
  const fixtures = readdirSync(fixtureDir).filter((name) => name.endsWith(".hx")).sort();
  if (fixtures.length === 0) {
    fail(`${label}: ${fixtureDir} has no negative fixtures.`);
  }
  for (const file of fixtures) {
    const name = basename(file, ".hx");
    const expected = expectedError(label, join(fixtureDir, file));
    const outputDir = join(outputRoot, name);
    rmSync(outputDir, { force: true, recursive: true });
    const result = compile(`negative.${name}`, outputDir);
    const output = `${result.stdout ?? ""}\n${result.stderr ?? ""}`;
    if (result.status === 0) {
      fail(`${label}: negative/${file} compiled, but it must fail with: ${expected}`);
    }
    const reported = output.split("\n").some((line) => line.includes(`negative/${file}:`) && line.includes(expected));
    if (!reported) {
      process.stdout.write(output);
      fail(`${label}: negative/${file} failed, but not with "${expected}" reported at negative/${file}.`);
    }
  }
  return fixtures.length;
}

function expectedError(label, path) {
  const lines = readFileSync(path, "utf8").split("\n").filter((line) => line.startsWith(expectedPrefix));
  const text = lines.length === 1 ? lines[0].slice(expectedPrefix.length).trim() : "";
  if (text === "") {
    fail(`${label}: ${path} must have exactly one non-empty "${expectedPrefix}" line.`);
  }
  return text;
}

function fail(message) {
  console.error(message);
  process.exit(1);
}

module.exports = { checkNegativeFixtures };

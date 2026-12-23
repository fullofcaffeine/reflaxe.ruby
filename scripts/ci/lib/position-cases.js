// Table-driven checks of the place and the text of RailsHx diagnostics.
//
// A case is one mistake, made as one text edit of a valid fixture:
//   { name, file, replace, with, at, message }
// `replace` occurs once in `file`. `at` is a file and one or more texts. The
// diagnostic must start at the last text; each text is searched after the one
// before it. `message` is a part of the diagnostic line. Because the fixture
// compiles without the edit, the edit is the only cause of the diagnostic.
//
// Each case is a compile of its own: an error of a build macro would hide the
// other mistakes of a shared compile.

const { cpSync, existsSync, mkdirSync, readFileSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");
const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));

/** Runs cases on `sourceDir`. `failures` collects one line for each problem. */
function positionCases({ sourceDir, workRoot }) {
  const failures = [];
  let count = 0;

  /** Compiles the fixture without an edit, and returns the output directory. */
  function compileValid() {
    const outputDir = join(workRoot, "out");
    const result = compile(sourceDir, outputDir, []);
    if (result.status !== 0 || result.output.includes("Warning")) {
      process.stderr.write(result.output);
      failures.push(`${sourceDir} must compile without a warning`);
    }
    return outputDir;
  }

  function expect({ name, file, replace, with: replacement, at, message }, { fails, tag = "", defines = [] }) {
    const id = `case_${count++}`;
    const caseDir = join(workRoot, id);
    cpSync(sourceDir, caseDir, { recursive: true });
    const edited = join(caseDir, file);
    const source = readFileSync(edited, "utf8");
    if (source.split(replace).length !== 2) {
      failures.push(`${name}: the text to replace must occur once in ${file}`);
      return;
    }
    writeFileSync(edited, source.replace(replace, () => replacement));

    const [atFile, ...texts] = at;
    const atSource = readFileSync(join(caseDir, atFile), "utf8");
    let offset = -1;
    for (const text of texts) {
      offset = atSource.indexOf(text, offset + 1);
      if (offset < 0) {
        failures.push(`${name}: ${atFile} does not contain ${JSON.stringify(text)}`);
        return;
      }
    }
    const before = atSource.slice(0, offset).split("\n");
    const place = `${join(id, atFile)}:${before.length}: `;
    const column = `characters ${before.at(-1).length + 1}-`;
    // For a range of more than one line, such as a class, Haxe prints the
    // lines and no column.
    const starts = [place + column, `${place}lines ${before.length}-`];

    const result = compile(caseDir, join(caseDir, "out"), defines);
    const problems = [];
    if ((result.status !== 0) !== fails) problems.push(fails ? "the compile passed" : "the compile failed");
    if (result.output.includes("Uncaught exception")) problems.push("a macro threw an exception");
    if (!result.output.split("\n").some((line) => starts.some((start) => line.includes(start)) && line.includes(tag) && line.includes(message))) {
      problems.push(`no "${tag}${message}" at ${place}${column}`);
    }
    if (problems.length > 0) {
      process.stderr.write(result.output);
      failures.push(`${name}: ${problems.join("; ")}`);
    }
  }

  return { compileValid, expect, failures };
}

function compile(sourceDir, outputDir, defines) {
  mkdirSync(outputDir, { recursive: true });
  const result = spawnSync("haxe", [
    "-D", `ruby_output=${outputDir}`,
    ...["reflaxe_runtime", "reflaxe_ruby_strict_examples", "reflaxe_ruby_rails", ...defines].flatMap((define) => ["-D", define]),
    "-cp", join(root, "src"), "-cp", sourceDir, "-cp", reflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "-main", "Main",
  ], { cwd: root, encoding: "utf8" });
  if (result.error) throw result.error;
  return { status: result.status, output: `${result.stdout}\n${result.stderr}` };
}

module.exports = { positionCases, reflaxeSrc };

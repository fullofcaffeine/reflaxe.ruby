const { chmodSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } = require("node:fs");
const { join, relative } = require("node:path");

// Proof that Rails ran the tests of a generated app, not only that the files
// exist and that the command exited with 0.
//
// Why: two real gaps passed every lane.
//   1. The todoapp copied the Haxe-authored tests into the app and then
//      deleted them with the rest of `test/`. `rails test` passed without them.
//   2. Seven runtime lanes ran `bundle exec rails test` in an app that had no
//      `bin/rails`. The `rails` command then does not see an app: it prints the
//      `rails new` usage text and exits with 0. No test ran, and the lane was
//      green.
// An exit status of 0 is not evidence. The test names in the output are.
//
// How: the lane runs `rails test -v`. Minitest then prints one line for each
// test, `ClassName#test_name = 0.01 s = .`. This module reads the test names
// from every `test/**/*_test.rb` file in the app and requires a passing line
// for each one. A new test, hand-written or compiled from Haxe, is checked
// with no change to the lane.

// Returns the `{ className, method }` pairs that a Minitest file declares,
// through `test "..." do` or `def test_...`.
function declaredMinitestTests(path) {
  const tests = [];
  let className = null;
  for (const line of readFileSync(path, "utf8").split(/\r?\n/)) {
    const classMatch = /^\s*class ([A-Za-z0-9_:]+)\s*</.exec(line);
    if (classMatch) {
      className = classMatch[1];
      continue;
    }
    const blockMatch = /^\s*test "((?:[^"\\]|\\.)*)" do\s*$/.exec(line);
    const methodMatch = /^\s*def (test_[A-Za-z0-9_]*[?!]?)\s*$/.exec(line);
    if (!blockMatch && !methodMatch) {
      continue;
    }
    if (!className) {
      throw new Error(`a test is declared before any class in ${path}`);
    }
    if (methodMatch) {
      tests.push({ className, method: methodMatch[1] });
      continue;
    }
    const description = blockMatch[1].replace(/\\(["\\])/g, "$1");
    if (description.includes("\\") || description.includes("#{")) {
      throw new Error(`cannot derive the Minitest method name for the test ${JSON.stringify(blockMatch[1])} in ${path}`);
    }
    // The rule of ActiveSupport::Testing::Declarative#test.
    tests.push({ className, method: `test_${description.replace(/\s+/g, "_")}` });
  }
  return tests;
}

function testFiles(appDir) {
  const found = [];
  const walk = (directory) => {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      const path = join(directory, entry.name);
      if (entry.isDirectory()) {
        walk(path);
      } else if (entry.isFile() && entry.name.endsWith("_test.rb")) {
        found.push(relative(appDir, path).split("\\").join("/"));
      }
    }
  };
  if (existsSync(join(appDir, "test"))) {
    walk(join(appDir, "test"));
  }
  return found.sort();
}

// Compares the output of `rails test -v` (or `ruby -Itest FILE -v`) with the
// test files of the app.
//   requiredFiles  files that must be in the app, such as the output of
//                  `@:railsTest` classes.
//   onlyFiles      limits the check to these files, for a command that ran
//                  only them.
//   knownFailures  `{ "Class#test_name": "reason" }`. A test that fails
//                  because of a bug that is filed but not fixed. It must run
//                  and must not pass; when it passes, the lane fails until the
//                  entry is removed. The list is printed on every run, so it
//                  cannot hide a failure.
function inspectRailsTestRun({ appDir, output, requiredFiles = [], onlyFiles = null, knownFailures = {} }) {
  const problems = [];
  const lines = output.split(/\r?\n/).map((line) => line.trimEnd());
  if (output.includes("rails new APP_PATH")) {
    problems.push("the `rails` command printed the `rails new` usage text: it did not find the app (bin/rails is missing), so no test ran");
  }
  const files = onlyFiles ?? testFiles(appDir);
  for (const required of requiredFiles) {
    if (!files.includes(required) || !existsSync(join(appDir, required))) {
      problems.push(`${required} is not in the app that Rails tested`);
    }
  }
  let passed = 0;
  const failedAsKnown = [];
  for (const file of files) {
    const path = join(appDir, file);
    if (!existsSync(path)) {
      continue;
    }
    let declared;
    try {
      declared = declaredMinitestTests(path);
    } catch (error) {
      problems.push(error.message);
      continue;
    }
    if (declared.length === 0) {
      problems.push(`${file} declares no test`);
    }
    for (const { className, method } of declared) {
      // A class inside a module prints with the module prefix. A test that
      // writes to stdout puts its text between the name and the result, so the
      // result is the first `N.NN s = X` after the name.
      const id = `${className}#${method}`;
      const name = `${id} = `;
      const start = lines.findIndex((candidate) => candidate.startsWith(name) || candidate.includes(`::${name}`));
      const result = start < 0 ? null : lines.slice(start).map((candidate) => /\d+\.\d+ s = (\S)$/.exec(candidate)).find(Boolean);
      const known = Object.hasOwn(knownFailures, id);
      if (start < 0) {
        problems.push(`Rails did not run ${id} (${file})`);
      } else if (!result) {
        problems.push(`${id} has no result line (${file})`);
      } else if (result[1] === "." && known) {
        problems.push(`${id} is in knownFailures but it passes now. Remove the entry.`);
      } else if (result[1] === ".") {
        passed += 1;
      } else if (known) {
        failedAsKnown.push(id);
      } else {
        problems.push(`${id} did not pass (${file})`);
      }
    }
  }
  for (const id of Object.keys(knownFailures)) {
    if (!failedAsKnown.includes(id) && !problems.some((problem) => problem.includes(id))) {
      problems.push(`knownFailures names ${id}, which no test file of the app declares`);
    }
  }
  const summary = lines.filter((line) => /^\d+ runs, \d+ assertions, /.test(line)).pop();
  const counts = summary ? /^(\d+) runs, \d+ assertions, (\d+) failures, (\d+) errors, (\d+) skips/.exec(summary) : null;
  if (!counts) {
    problems.push("the output has no Minitest summary line (`N runs, N assertions, ...`), so the test run did not finish");
  } else if (Number(counts[1]) === 0) {
    problems.push(`Rails ran no test: ${summary}`);
  } else if (Number(counts[2]) + Number(counts[3]) !== failedAsKnown.length || Number(counts[4]) !== 0) {
    problems.push(`the Minitest summary does not match ${passed} passing and ${failedAsKnown.length} known failing test(s): ${summary}`);
  }
  return { problems, passed, failedAsKnown, files, summary };
}

// Fails the lane unless Rails ran every test that the app declares, and every
// test passed except the listed known failures. Run the Rails command with
// `allowFailure`, so that this function reports the result.
function requireRailsRanTests({ label, appDir, output, requiredFiles = [], onlyFiles = null, knownFailures = {} }) {
  const { problems, passed, failedAsKnown, files, summary } = inspectRailsTestRun({ appDir, output, requiredFiles, onlyFiles, knownFailures });
  if (problems.length > 0) {
    process.stdout.write(output);
    for (const problem of problems) {
      console.error(`[${label}] ERROR: ${problem}`);
    }
    console.error(`[${label}] Every test file of the app must run in Rails. An exit status of 0 is not enough.`);
    process.exit(1);
  }
  for (const id of failedAsKnown) {
    console.log(`[${label}] KNOWN FAILURE (not fixed): ${id}: ${knownFailures[id]}`);
  }
  const haxeAuthored = requiredFiles.length > 0 ? `, ${requiredFiles.length} of them compiled from Haxe` : "";
  const known = failedAsKnown.length > 0 ? `; ${failedAsKnown.length} known failure(s) listed above` : "";
  console.log(`[${label}] Rails ran ${passed + failedAsKnown.length} test(s) from ${files.length} file(s)${haxeAuthored}, ${passed} passed${known}: ${summary}`);
}

// Writes the files that make a generated runtime app visible to the `rails`
// command: `bin/rails`, and a `Rakefile` when the app has none.
//
// `bundle exec rails ...` finds the app only through `bin/rails`; without it
// the command prints the `rails new` usage text and exits with 0. `rails test`
// also loads the Rakefile (for `test:prepare`). Rake looks for it in the
// parent directories, so an app below this repository without its own
// Rakefile would run the repository's `test/` directory.
function writeRailsCommandFiles(appDir) {
  const bin = join(appDir, "bin", "rails");
  mkdirSync(join(appDir, "bin"), { recursive: true });
  writeFileSync(bin, [
    "#!/usr/bin/env ruby",
    'APP_PATH = File.expand_path("../config/application", __dir__)',
    'require "bundler/setup"',
    'require "rails/commands"',
    "",
  ].join("\n"));
  chmodSync(bin, 0o755);
  const rakefile = join(appDir, "Rakefile");
  if (!existsSync(rakefile)) {
    writeFileSync(rakefile, 'require_relative "config/application"\n\nRails.application.load_tasks\n');
  }
}

module.exports = { declaredMinitestTests, inspectRailsTestRun, requireRailsRanTests, writeRailsCommandFiles };

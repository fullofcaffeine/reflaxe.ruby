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
//
// RSpec (`framework: "rspec"`): the lane runs `rspec --format documentation`.
// RSpec then prints each example group, and below it each example, indented
// by two spaces for each level, and at the end `N examples, N failures`:
//
//   CommentHaxeSpec
//     generated model relation is typed
//     a failing example (FAILED - 1)
//
// The module reads the groups and examples of every `spec/**/*_spec.rb` file
// and requires a passing line for each example, in the same way.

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
    const description = rubyStringText(blockMatch[1], path, "Minitest method name for the test");
    // The rule of ActiveSupport::Testing::Declarative#test.
    tests.push({ className, method: `test_${description.replace(/\s+/g, "_")}` });
  }
  return tests;
}

// Returns the `{ groups, description }` pairs that an RSpec file declares:
// `it "..." do` (or `specify`/`example`) inside `RSpec.describe ... do`,
// `describe ... do`, or `context ... do` blocks. A group is named by a string
// or by a constant, which RSpec prints as its name. The nesting comes from the
// indentation, as in the files that RailsHx and `rails generate rspec` write.
function declaredRspecExamples(path) {
  const examples = [];
  const stack = [];
  for (const line of readFileSync(path, "utf8").split(/\r?\n/)) {
    const groupMatch = /^(\s*)(?:RSpec\.)?(?:describe|context) (?:"((?:[^"\\]|\\.)*)"|([A-Z][A-Za-z0-9_:]*))(?:,.*)? do\s*$/.exec(line);
    const exampleMatch = /^(\s*)(?:it|specify|example) "((?:[^"\\]|\\.)*)"(?:,.*)? do\s*$/.exec(line);
    const match = groupMatch ?? exampleMatch;
    if (!match) {
      continue;
    }
    const indent = match[1].length;
    while (stack.length > 0 && stack[stack.length - 1].indent >= indent) {
      stack.pop();
    }
    if (groupMatch) {
      const name = groupMatch[2] === undefined ? groupMatch[3] : rubyStringText(groupMatch[2], path, "RSpec group name");
      stack.push({ indent, name });
      continue;
    }
    if (stack.length === 0) {
      throw new Error(`an example is declared outside any example group in ${path}`);
    }
    examples.push({ groups: stack.map((group) => group.name), description: rubyStringText(exampleMatch[2], path, "RSpec example name") });
  }
  return examples;
}

// The text of a double-quoted Ruby string literal, for the escapes that test
// names use. A name with other escapes or with interpolation is rejected,
// because the name that the runner prints cannot then be derived.
function rubyStringText(literal, path, what) {
  const text = literal.replace(/\\(["\\])/g, "$1");
  if (text.includes("\\") || text.includes("#{")) {
    throw new Error(`cannot derive the ${what} ${JSON.stringify(literal)} in ${path}`);
  }
  return text;
}

// What differs between the two runners: where the files are, how a file names
// its tests, how the output reports one test, and the summary line.
//   result(lines, test)  null when the output does not name the test, "" when
//                        it names the test without a result, "." when the
//                        test passed, or another mark when it did not.
//   summaryProblem(...)  a problem with the summary line, or null.
const frameworks = {
  minitest: {
    runner: "Rails",
    noun: "test",
    directory: "test",
    suffix: "_test.rb",
    declared(path) {
      return declaredMinitestTests(path).map(({ className, method }) => ({ id: `${className}#${method}` }));
    },
    result(lines, { id }) {
      // A class inside a module prints with the module prefix. A test that
      // writes to stdout puts its text between the name and the result, so the
      // result is the first `N.NN s = X` after the name.
      const name = `${id} = `;
      const start = lines.findIndex((candidate) => candidate.startsWith(name) || candidate.includes(`::${name}`));
      if (start < 0) {
        return null;
      }
      const result = lines.slice(start).map((candidate) => /\d+\.\d+ s = (\S)$/.exec(candidate)).find(Boolean);
      return result ? result[1] : "";
    },
    summaryLine(lines) {
      return lines.filter((line) => /^\d+ runs, \d+ assertions, /.test(line)).pop();
    },
    summaryProblem(summary, passed, knownFailed) {
      const counts = summary ? /^(\d+) runs, \d+ assertions, (\d+) failures, (\d+) errors, (\d+) skips/.exec(summary) : null;
      if (!counts) {
        return "the output has no Minitest summary line (`N runs, N assertions, ...`), so the test run did not finish";
      }
      if (Number(counts[1]) === 0) {
        return `Rails ran no test: ${summary}`;
      }
      if (Number(counts[2]) + Number(counts[3]) !== knownFailed || Number(counts[4]) !== 0) {
        return `the Minitest summary does not match ${passed} passing and ${knownFailed} known failing test(s): ${summary}`;
      }
      return null;
    },
  },
  rspec: {
    runner: "RSpec",
    noun: "example",
    directory: "spec",
    suffix: "_spec.rb",
    declared(path) {
      // The id is the full description that RSpec prints for a failure.
      return declaredRspecExamples(path).map(({ groups, description }) => ({ id: [...groups, description].join(" "), groups, description }));
    },
    result(lines, { groups, description }) {
      // Rebuild the group path of each line from its indentation. Lines at
      // the left margin, such as the summary, start a new path.
      const path = [];
      let found = null;
      for (const line of lines) {
        const text = line.trimStart();
        const indent = line.length - text.length;
        if (text === "" || indent % 2 !== 0) {
          continue;
        }
        const depth = indent / 2;
        if (depth > path.length) {
          continue;
        }
        path.length = depth;
        if (depth === groups.length && groups.every((group, index) => path[index] === group)) {
          if (text === description) {
            return ".";
          }
          if (text.startsWith(`${description} (FAILED - `)) {
            found = "F";
          } else if (text.startsWith(`${description} (PENDING: `)) {
            found = found ?? "*";
          }
        }
        path.push(text);
      }
      return found;
    },
    summaryLine(lines) {
      return lines.filter((line) => /^\d+ examples?, \d+ failures?/.test(line)).pop();
    },
    summaryProblem(summary, passed, knownFailed) {
      const counts = summary ? /^(\d+) examples?, (\d+) failures?(?:, (\d+) pending)?(?:, (\d+) errors? occurred outside of examples)?$/.exec(summary) : null;
      if (!counts) {
        return "the output has no RSpec summary line (`N examples, N failures`), so the run did not finish";
      }
      if (Number(counts[1]) === 0) {
        return `RSpec ran no example: ${summary}`;
      }
      if (Number(counts[1]) !== passed + knownFailed || Number(counts[2]) !== knownFailed || Number(counts[3] ?? 0) !== 0 || Number(counts[4] ?? 0) !== 0) {
        return `the RSpec summary does not match ${passed} passing and ${knownFailed} known failing example(s): ${summary}`;
      }
      return null;
    },
  },
};

function testFiles(appDir, framework) {
  const found = [];
  const walk = (directory) => {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      const path = join(directory, entry.name);
      if (entry.isDirectory()) {
        walk(path);
      } else if (entry.isFile() && entry.name.endsWith(framework.suffix)) {
        found.push(relative(appDir, path).split("\\").join("/"));
      }
    }
  };
  if (existsSync(join(appDir, framework.directory))) {
    walk(join(appDir, framework.directory));
  }
  return found.sort();
}

// Compares the output of `rails test -v` (or `ruby -Itest FILE -v`), or of
// `rspec --format documentation` with `framework: "rspec"`, with the test
// files of the app.
//   requiredFiles  files that must be in the app, such as the output of
//                  `@:railsTest` classes.
//   onlyFiles      limits the check to these files, for a command that ran
//                  only them.
//   knownFailures  `{ "Class#test_name": "reason" }` (for RSpec, the full
//                  description: `Group example`). A test that fails
//                  because of a bug that is filed but not fixed. It must run
//                  and must not pass; when it passes, the lane fails until the
//                  entry is removed. The list is printed on every run, so it
//                  cannot hide a failure.
function inspectRailsTestRun({ appDir, output, requiredFiles = [], onlyFiles = null, knownFailures = {}, framework: frameworkName = "minitest" }) {
  const framework = frameworks[frameworkName];
  if (!framework) {
    throw new Error(`unknown test framework ${frameworkName}`);
  }
  const problems = [];
  const lines = output.split(/\r?\n/).map((line) => line.trimEnd());
  if (output.includes("rails new APP_PATH")) {
    problems.push("the `rails` command printed the `rails new` usage text: it did not find the app (bin/rails is missing), so no test ran");
  }
  const files = onlyFiles ?? testFiles(appDir, framework);
  for (const required of requiredFiles) {
    if (!files.includes(required) || !existsSync(join(appDir, required))) {
      problems.push(`${required} is not in the app that ${framework.runner} tested`);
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
      declared = framework.declared(path);
    } catch (error) {
      problems.push(error.message);
      continue;
    }
    if (declared.length === 0) {
      problems.push(`${file} declares no test`);
    }
    for (const test of declared) {
      const { id } = test;
      const result = framework.result(lines, test);
      const known = Object.hasOwn(knownFailures, id);
      if (result === null) {
        problems.push(`${framework.runner} did not run ${id} (${file})`);
      } else if (result === "") {
        problems.push(`${id} has no result line (${file})`);
      } else if (result === "." && known) {
        problems.push(`${id} is in knownFailures but it passes now. Remove the entry.`);
      } else if (result === ".") {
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
  const summary = framework.summaryLine(lines);
  const summaryProblem = framework.summaryProblem(summary, passed, failedAsKnown.length);
  if (summaryProblem) {
    problems.push(summaryProblem);
  }
  return { problems, passed, failedAsKnown, files, summary };
}

// Fails the lane unless Rails ran every test that the app declares, and every
// test passed except the listed known failures. Run the Rails command with
// `allowFailure`, so that this function reports the result.
function requireRailsRanTests({ label, appDir, output, requiredFiles = [], onlyFiles = null, knownFailures = {}, framework = "minitest" }) {
  const { problems, passed, failedAsKnown, files, summary } = inspectRailsTestRun({ appDir, output, requiredFiles, onlyFiles, knownFailures, framework });
  const { runner, noun } = frameworks[framework];
  if (problems.length > 0) {
    process.stdout.write(output);
    for (const problem of problems) {
      console.error(`[${label}] ERROR: ${problem}`);
    }
    console.error(`[${label}] Every test file of the app must run in ${runner}. An exit status of 0 is not enough.`);
    process.exit(1);
  }
  for (const id of failedAsKnown) {
    console.log(`[${label}] KNOWN FAILURE (not fixed): ${id}: ${knownFailures[id]}`);
  }
  const haxeAuthored = requiredFiles.length > 0 ? `, ${requiredFiles.length} of them compiled from Haxe` : "";
  const known = failedAsKnown.length > 0 ? `; ${failedAsKnown.length} known failure(s) listed above` : "";
  console.log(`[${label}] ${runner} ran ${passed + failedAsKnown.length} ${noun}(s) from ${files.length} file(s)${haxeAuthored}, ${passed} passed${known}: ${summary}`);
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

module.exports = { declaredMinitestTests, declaredRspecExamples, inspectRailsTestRun, requireRailsRanTests, writeRailsCommandFiles };

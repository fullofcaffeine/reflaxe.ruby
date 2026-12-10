#!/usr/bin/env node

// Checks lib/rails-test-evidence.js against the failures that it exists to
// catch. Each case is a small app directory and a `rails test -v` output.
// The runtime lanes depend on this module to decide that Rails ran their
// tests, so a mistake here would make those lanes pass without a test run.
// No Rails is needed. rails-app-generator-smoke.js runs this script first.

const { mkdirSync, mkdtempSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join } = require("node:path");
const { tmpdir } = require("node:os");
const { inspectRailsTestRun } = require("./lib/rails-test-evidence");

const appDir = mkdtempSync(join(tmpdir(), "railshx-test-evidence."));
const generated = "test/generated/models/todo_haxe_test.rb";
const handWritten = "test/models/todo_test.rb";

function write(relativePath, content) {
  const path = join(appDir, relativePath);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
}

function fail(message) {
  console.error(`[rails-test-evidence] ERROR: ${message}`);
  process.exit(1);
}

// `expected` is a list of text parts; each must be in one reported problem. An
// empty list means that the run must be accepted.
function expectProblems(name, options, expected) {
  const { problems } = inspectRailsTestRun({ appDir, ...options });
  if (expected.length === 0 && problems.length > 0) {
    fail(`${name}: a good test run was rejected: ${problems.join(" | ")}`);
  }
  for (const part of expected) {
    if (!problems.some((problem) => problem.includes(part))) {
      fail(`${name}: no problem mentions ${JSON.stringify(part)}. Problems: ${problems.join(" | ") || "none"}`);
    }
  }
}

const passed = [
  "Run options: -v --seed 1",
  "",
  "TodoHaxeTest#test_generated_model_relation_is_typed = 0.01 s = .",
  // A test that prints puts its text between the name and the result.
  "TodoTest#test_saves = app/models/todo.rb:3: trace",
  "0.00 s = .",
  "Admin::TodoTest#test_admin_scope = 0.00 s = .",
  "",
].join("\n");
const summary = (runs, failures, errors) => `${runs} runs, ${runs} assertions, ${failures} failures, ${errors} errors, 0 skips\n`;

try {
  write(generated, 'require "test_helper"\n\nclass TodoHaxeTest < ActiveSupport::TestCase\n  test "generated model relation is typed" do\n    assert true\n  end\nend\n');
  write(handWritten, 'require "test_helper"\n\nclass TodoTest < ActiveSupport::TestCase\n  def test_saves\n    assert true\n  end\nend\n\nmodule Admin\n  class TodoTest < ActiveSupport::TestCase\n    test "admin scope" do\n      assert true\n    end\n  end\nend\n');

  expectProblems("clean run", { output: passed + summary(3, 0, 0), requiredFiles: [generated] }, []);

  // The command of a lane whose app has no bin/rails. It exits with 0.
  expectProblems("rails new usage text", { output: "Usage:\n  rails new APP_PATH [options]\n" }, ["bin/rails is missing", "no Minitest summary line"]);

  // The todoapp gap: the generated file is not in the app when Rails runs.
  expectProblems("generated file not in the app", {
    output: passed + summary(3, 0, 0),
    requiredFiles: ["test/generated/controllers/todos_haxe_request_test.rb"],
  }, ["todos_haxe_request_test.rb is not in the app"]);

  // The file exists, but Rails did not load it (a runner that reads another directory).
  expectProblems("declared test missing from the output", {
    output: passed.replace("TodoHaxeTest#test_generated_model_relation_is_typed = 0.01 s = .\n", "") + summary(2, 0, 0),
  }, ["Rails did not run TodoHaxeTest#test_generated_model_relation_is_typed"]);

  const failed = passed.replace("TodoHaxeTest#test_generated_model_relation_is_typed = 0.01 s = .", "TodoHaxeTest#test_generated_model_relation_is_typed = 0.01 s = E");
  const id = "TodoHaxeTest#test_generated_model_relation_is_typed";
  expectProblems("failing test", { output: failed + summary(3, 0, 1) }, [`${id} did not pass`]);
  expectProblems("known failure", { output: failed + summary(3, 0, 1), knownFailures: { [id]: "a filed bug" } }, []);
  expectProblems("known failure that passes", { output: passed + summary(3, 0, 0), knownFailures: { [id]: "a filed bug" } }, ["passes now. Remove the entry"]);
  expectProblems("known failure for a test that does not exist", {
    output: passed + summary(3, 0, 0),
    knownFailures: { "TodoTest#test_removed": "a filed bug" },
  }, ["knownFailures names TodoTest#test_removed"]);

  expectProblems("no test ran", { output: summary(0, 0, 0), onlyFiles: [] }, ["Rails ran no test"]);
  expectProblems("a failure that no listed test explains", { output: passed + summary(4, 1, 0) }, ["does not match 3 passing and 0 known failing"]);

  checkRspec();
} finally {
  rmSync(appDir, { force: true, recursive: true });
}

// The same failures for an RSpec app and the output of
// `rspec --format documentation`. The app also has the Minitest files above,
// which an RSpec check must not read.
function checkRspec() {
  const generatedSpec = "spec/generated/models/comment_haxe_spec.rb";
  write(generatedSpec, '# Generated by RailsHx from @:railsTest.\nrequire "rails_helper"\n\nRSpec.describe "CommentHaxeSpec", type: :model do\n  it "generated model relation is typed" do\n    expect(Comment.all()).not_to be_nil\n  end\nend\n');
  write("spec/models/comment_spec.rb", 'require "rails_helper"\n\nRSpec.describe Comment, type: :model do\n  describe "validations" do\n    it "requires a \\"body\\"" do\n      expect(Comment.new).not_to be_valid\n    end\n  end\n\n  it "saves" do\n    expect(Comment.create!(body: "x")).to be_persisted\n  end\nend\n');
  const rspec = (options) => ({ framework: "rspec", ...options });
  const examples = [
    "",
    "CommentHaxeSpec",
    "  generated model relation is typed",
    "",
    "Comment",
    "  validations",
    '    requires a "body"',
    "  saves",
    "",
    "Finished in 0.01 seconds (files took 0.5 seconds to load)",
    "",
  ].join("\n");
  const generatedId = "CommentHaxeSpec generated model relation is typed";
  const rspecSummary = (count, failures, extra = "") => `${count} examples, ${failures} failure${failures === 1 ? "" : "s"}${extra}\n`;

  expectProblems("clean RSpec run", rspec({ output: examples + rspecSummary(3, 0), requiredFiles: [generatedSpec] }), []);

  // The runner did not start: `bundle exec rspec` without the rspec-rails gem.
  expectProblems("no RSpec output", rspec({ output: "bundler: command not found: rspec\n" }), [
    `RSpec did not run ${generatedId}`,
    "no RSpec summary line",
  ]);

  expectProblems("generated spec not in the app", rspec({
    output: examples + rspecSummary(3, 0),
    requiredFiles: ["spec/generated/controllers/comments_request_haxe_spec.rb"],
  }), ["comments_request_haxe_spec.rb is not in the app that RSpec tested"]);

  // The same description under another group is not the declared example.
  const regrouped = examples.replace("CommentHaxeSpec\n  generated model relation is typed\n\n", "").replace("  saves\n", "  saves\n  generated model relation is typed\n");
  expectProblems("example missing from its group", rspec({ output: regrouped + rspecSummary(3, 0) }), [`RSpec did not run ${generatedId}`]);

  const failed = examples.replace("  generated model relation is typed", "  generated model relation is typed (FAILED - 1)");
  expectProblems("failing example", rspec({ output: failed + rspecSummary(3, 1) }), [`${generatedId} did not pass`]);
  expectProblems("known failing example", rspec({ output: failed + rspecSummary(3, 1), knownFailures: { [generatedId]: "a filed bug" } }), []);
  expectProblems("known failing example that passes", rspec({ output: examples + rspecSummary(3, 0), knownFailures: { [generatedId]: "a filed bug" } }), ["passes now. Remove the entry"]);

  const pending = examples.replace("  generated model relation is typed", "  generated model relation is typed (PENDING: Not yet implemented)");
  expectProblems("pending example", rspec({ output: pending + rspecSummary(3, 0, ", 1 pending") }), [
    `${generatedId} did not pass`,
    "does not match 2 passing and 0 known failing",
  ]);

  // A spec file that does not load: RSpec reports no example and exits.
  expectProblems("load error", rspec({ output: "An error occurred while loading ./spec/models/comment_spec.rb.\n" + rspecSummary(0, 0, ", 1 error occurred outside of examples") }), [
    "RSpec ran no example",
    `RSpec did not run ${generatedId}`,
  ]);

  // RSpec ran an example that the files do not declare in a form this module reads.
  expectProblems("unread example", rspec({ output: examples + rspecSummary(4, 0) }), ["does not match 3 passing and 0 known failing"]);
}

console.log("[rails-test-evidence] OK");

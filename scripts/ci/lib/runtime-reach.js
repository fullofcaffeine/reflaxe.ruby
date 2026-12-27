// Finds a file of generated Rails-native output that uses the hxruby runtime
// when nothing that loads before it provides the runtime.
//
// Rails loads a generated file on its own: a view when it renders, a class
// through Zeitwerk, a test or a mailer preview by path. So one of these must be
// true for each file that names `HXRuby` or `HxException`:
//   - the file requires that runtime file itself; or
//   - an initializer in the same output loads it. Rails runs the initializers
//     before it loads any of the other kinds, eager or not.
// The compiler decides this in `RailsStdSupport.loadsRuntime`. This check reads
// the written files, so it also covers a new kind of output that no rule names.
//
// A comment, and the text of a view outside its code tags, do not count.

const { existsSync, readFileSync, readdirSync } = require("node:fs");
const { join, relative, sep } = require("node:path");

const RUNTIME = [
  { constant: /\bHXRuby\b/, file: "hxruby/core" },
  { constant: /\bHxException\b/, file: "hxruby/hx_exception" },
];

/** One line for each problem. Output of another layout or of plain Ruby has none. */
function unreachableRuntimeUses(outputDir) {
  // The legacy layout loads the whole runtime in one initializer.
  if (!existsSync(join(outputDir, ".railshx", "manifest.json")) || existsSync(join(outputDir, "config/initializers/hxruby_autoload.rb"))) {
    return [];
  }
  const files = walk(outputDir).filter((path) => /\.(rb|erb)$/.test(path) && !isLoadedByName(path));
  const text = new Map(files.map((path) => [path, code(path, readFileSync(join(outputDir, path), "utf8"))]));
  const initializers = files.filter((path) => path.startsWith("config/initializers/")).map((path) => text.get(path)).join("\n");
  const problems = [];
  for (const [path, source] of text) {
    for (const { constant, file } of RUNTIME) {
      if (constant.test(source) && !source.includes(file) && !initializers.includes(file)) {
        problems.push(`${path} uses ${constant.source.replaceAll("\\b", "")}, but neither this file nor an initializer loads ${file}.rb`);
      }
    }
  }
  return problems;
}

// The runtime itself, the std files (their initializer loads the runtime first), and run.rb.
function isLoadedByName(path) {
  return path === "run.rb" || path.includes("/railshx/runtime/");
}

function code(path, text) {
  return path.endsWith(".erb") ? (text.match(/<%(?!#)[\s\S]*?%>/g) ?? []).join("\n") : text.replace(/^\s*#.*$/gm, "");
}

function walk(root) {
  const files = [];
  const visit = (current) => {
    for (const entry of readdirSync(current, { withFileTypes: true })) {
      const path = join(current, entry.name);
      if (entry.isDirectory()) visit(path);
      else files.push(relative(root, path).split(sep).join("/"));
    }
  };
  visit(root);
  return files.sort();
}

module.exports = { unreachableRuntimeUses };

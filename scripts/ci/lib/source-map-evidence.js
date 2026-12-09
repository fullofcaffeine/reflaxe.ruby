const { existsSync, readFileSync } = require("node:fs");
const { dirname, join } = require("node:path");

// Evidence that a Genes client build wrote a usable source map for a module.
//
// Why: the client build files once passed `-D source-map`, but Genes 0.4.14
// only reads `-D js-source-map`, so no map was written (bead
// haxe_ruby-5ef1.14). The tests checked the flag text, so nothing failed.
// These checks read the emitted files instead.
//
// How: the module must end with a `sourceMappingURL` comment (Propshaft
// rewrites only a trailing comment to the digested map path), the named map
// must exist beside the module, and it must be a version 3 map with mappings.
// With `haxeSource`, the map must list that Haxe file. With `embedsSources`,
// it must also carry the file's text, because Rails serves the map but never
// the `.hx` file.
//
// Returns a list of problems; an empty list means the module passed. The
// caller decides how to fail.
function sourceMapProblems(jsPath, { haxeSource = null, embedsSources = false } = {}) {
  if (!existsSync(jsPath)) {
    return [`${jsPath} does not exist`];
  }
  const match = readFileSync(jsPath, "utf8").match(/\/\/# sourceMappingURL=(\S+\.map)\s*$/);
  if (!match) {
    return [`${jsPath} does not end with a sourceMappingURL comment`];
  }
  const mapPath = join(dirname(jsPath), match[1]);
  if (!existsSync(mapPath)) {
    return [`${jsPath} names the source map ${match[1]}, but ${mapPath} does not exist`];
  }
  let map;
  try {
    map = JSON.parse(readFileSync(mapPath, "utf8"));
  } catch (error) {
    return [`${mapPath} is not valid JSON: ${error.message}`];
  }
  const problems = [];
  if (map.version !== 3 || typeof map.mappings !== "string" || map.mappings.length === 0) {
    problems.push(`${mapPath} is not a version 3 source map with mappings`);
  }
  if (haxeSource) {
    const sources = Array.isArray(map.sources) ? map.sources : [];
    const index = sources.findIndex((source) => typeof source === "string" && source.endsWith(haxeSource));
    if (index < 0) {
      problems.push(`${mapPath} does not list ${haxeSource} in its sources`);
    } else if (embedsSources) {
      const text = Array.isArray(map.sourcesContent) ? map.sourcesContent[index] : null;
      if (typeof text !== "string" || text.length === 0) {
        problems.push(`${mapPath} does not embed the text of ${haxeSource}`);
      }
    }
  }
  return problems;
}

module.exports = { sourceMapProblems };

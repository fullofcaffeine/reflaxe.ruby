"use strict";

// The Ruby compile workloads that the benchmark scripts share.
//
// `stable-viability.js` (npm run benchmark:stable) times the whole compile
// against broad runaway caps. `stage-attribution.js` (npm run
// benchmark:stages) splits the same compiles into compiler stages. Both build
// their command lines here, so their numbers describe the same work.

const { join, resolve } = require("node:path");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");

const rubyCompileWorkloads = Object.freeze({
  hello_world_compile: Object.freeze({
    source: join(root, "examples", "hello_world"),
    rails: false,
    extra: Object.freeze(["-main", "Main"]),
  }),
  rubyhx_cli_compile: Object.freeze({
    source: join(root, "examples", "rubyhx_cli"),
    rails: false,
    extra: Object.freeze(["--dce", "full", "-main", "Main"]),
  }),
  railshx_server_compile: Object.freeze({
    source: join(root, "examples", "todoapp_rails", "src"),
    rails: true,
    extra: Object.freeze(todoappSourcesArgs(join(root, "examples", "todoapp_rails", "src"))),
  }),
});

// A direct compile of `workload` into `destination`. `defines` adds `-D` flags
// after the target defines; the stable benchmark passes none.
function rubyCompilerArgs(destination, workload, reflaxe, defines = []) {
  return [
    "-D", `ruby_output=${destination}`,
    "-D", "reflaxe_runtime",
    ...(workload.rails ? ["-D", "reflaxe_ruby_rails"] : []),
    ...defines.flatMap((define) => ["-D", define]),
    "-cp", join(root, "src"),
    "-cp", workload.source,
    "-cp", reflaxe,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro", "reflaxe.ruby.CompilerInit.Start()",
    ...workload.extra,
  ];
}

module.exports = { rubyCompileWorkloads, rubyCompilerArgs };

#!/usr/bin/env node

const { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync } = require("node:fs");
const { dirname, join, resolve, relative } = require("node:path");
const { spawnSync } = require("node:child_process");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "route_parity_hx_check");
const generatedRoot = join(root, "lib", "hxruby", "generated", "route_parity");
const update = process.env.UPDATE_ROUTE_PARITY_GENERATED === "1";

const trackedFiles = [
  "hxruby/core.rb",
  "ruby/native_hash_entry.rb",
  "ruby/native_hash.rb",
  "hxruby/generators/routes/devise_expected_field.rb",
  "hxruby/generators/routes/manifest_route.rb",
  "hxruby/generators/routes/rails_route.rb",
  "hxruby/generators/routes/parity_core.rb",
];

rmSync(outputDir, { force: true, recursive: true });

const compile = spawnSync("haxe", [
  "-D",
  `ruby_output=${outputDir}`,
  "-D",
  "reflaxe_runtime",
  "-cp",
  "src",
  "-cp",
  "tools/route_parity_hx/src_haxe",
  "-cp",
  "vendor/reflaxe/src",
  "--macro",
  "reflaxe.ruby.CompilerBootstrap.Start()",
  "--macro",
  "reflaxe.ruby.CompilerInit.Start()",
  "-main",
  "hxruby.generators.routes.ParityCore",
], {
  cwd: root,
  encoding: "utf8",
  stdio: ["ignore", "pipe", "pipe"],
});

if (compile.status !== 0) {
  process.stdout.write(compile.stdout);
  process.stderr.write(compile.stderr);
  process.exit(compile.status ?? 1);
}

// The compiled tool gets its own copy of the HXRuby runtime. The gem already
// loads runtime/hxruby/core.rb, so the committed copy is a shim that requires
// the gem's file: two copies would define every runtime constant twice. The
// shim is only correct while the compiled copy equals the gem's runtime.
const sharedRuntime = {
  "hxruby/core.rb": {
    runtime: join(root, "runtime", "hxruby", "core.rb"),
    shimLine: 'require_relative "../../../core"',
  },
};

for (const relativePath of trackedFiles) {
  const compiled = join(outputDir, relativePath);
  const committed = join(generatedRoot, relativePath);
  if (!existsSync(compiled)) {
    console.error(`Route parity dogfood compile did not produce ${relativePath}`);
    process.exit(1);
  }

  const shared = sharedRuntime[relativePath];
  if (shared) {
    if (readFileSync(compiled, "utf8") !== readFileSync(shared.runtime, "utf8")) {
      console.error(`The route parity tool's compiled ${relativePath} differs from ${relative(root, shared.runtime)}.`);
      console.error("The committed shim loads the gem's runtime instead of the compiled copy, so the two must stay identical.");
      process.exit(1);
    }
    const shim = existsSync(committed) ? readFileSync(committed, "utf8") : "";
    if (!shim.split("\n").includes(shared.shimLine) || /^\s*(module|class)\s/m.test(shim)) {
      console.error(`Committed ${relativePath} must be a shim that only requires the gem's runtime (${shared.shimLine}).`);
      process.exit(1);
    }
    continue;
  }

  if (update) {
    mkdirSync(dirname(committed), { recursive: true });
    copyFileSync(compiled, committed);
    continue;
  }

  if (!existsSync(committed)) {
    console.error(`Missing committed route parity generated file: ${relativePath}`);
    process.exit(1);
  }

  if (readFileSync(compiled, "utf8") !== readFileSync(committed, "utf8")) {
    console.error(`Committed route parity generated Ruby is stale: ${relativePath}`);
    console.error("Run `UPDATE_ROUTE_PARITY_GENERATED=1 npm run test:route-parity-dogfood` and commit the regenerated files.");
    process.exit(1);
  }
}

const parityCore = readFileSync(join(generatedRoot, "hxruby/generators/routes/parity_core.rb"), "utf8");
for (const expectedSnippet of [
  'require "json"',
  "JSON.parse(manifest_json",
  "JSON.parse(devise_facts_json",
  "File.read(manifest_path",
  "File.read(devise_facts_path",
]) {
  if (!parityCore.includes(expectedSnippet)) {
    console.error(`Generated route parity core no longer dogfoods Ruby API usage: missing ${expectedSnippet}`);
    process.exit(1);
  }
}

if (update) {
  console.log("Updated committed route parity generated Ruby from Haxe source.");
}

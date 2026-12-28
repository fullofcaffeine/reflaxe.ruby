#!/usr/bin/env node

const { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, reportHaxeFailure, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const sourceDir = join(root, "test", ".generated", "runtime_usage_src");
const outputDir = join(root, "test", ".generated", "runtime_usage");

const allowedHelpers = new Set([
  "array_get",
  "array_index_of",
  "array_insert",
  "array_join",
  "array_last_index_of",
  "array_remove",
  "array_resize",
  "array_slice",
  "array_sort",
  "array_splice",
  "array_write_index",
  "attribute_field",
  // A call without a static function type: Haxe passes null for an argument that
  // the call leaves out, and a Struct member can hold the called function.
  "callable",
  "called_field",
  "checked_cast",
  "dynamic_add",
  "dynamic_compare",
  "dynamic_equal?",
  "enum_eq",
  "enum_index",
  "enum_parameters",
  "enum_tag",
  // A structure field of function type: a Struct member gives its function.
  "function_field",
  "int_key",
  "is_of_type",
  "iterator",
  "json_prepare",
  "json_reject_lax_syntax",
  "json_replace_lone_surrogates",
  "key_value_iterator",
  "map_string",
  "math_binary",
  "math_divide",
  "math_remainder",
  // A lambda method value of a String or Array member keeps its receiver and
  // member, so Reflect.compareMethods finds two values of one member equal.
  "method_value",
  // A method of a structure type whose value can be an object literal, in a
  // program that has one (`{hasNext: ..., next: ...}` as an Iterator).
  "method_receiver",
  "math_fceil",
  "math_ffloor",
  "math_fround",
  "math_max",
  "math_min",
  "math_pow",
  "math_round",
  "math_unary",
  "method",
  "native_iterator",
  "parse_float",
  "parse_int",
  "reflect_call_method",
  "reflect_compare",
  "reflect_compare_methods",
  "reflect_copy",
  "reflect_delete_field",
  "reflect_field",
  "reflect_fields",
  "reflect_get_property",
  "reflect_has_field",
  "reflect_is_enum_value",
  "reflect_is_function",
  "reflect_is_object",
  "reflect_make_var_args",
  "reflect_set_field",
  "reflect_set_property",
  "regexp_source",
  "set_field",
  "stack_frames",
  "string_char_at",
  "string_char_code_at",
  "string_compare",
  "string_index_of",
  "string_last_index_of",
  "string_split",
  "string_substr",
  "string_substring",
  "string_tools_fast_code_at",
  "string_tools_is_eof",
  "string_tools_is_space",
  "string_tools_lpad",
  "string_tools_rpad",
  "stringify",
  "type_all_enums",
  "type_class_fields",
  "type_class_name",
  "type_create_empty_instance",
  "type_create_enum",
  "type_create_enum_index",
  "type_create_instance",
  "type_enum_constructs",
  "type_enum_name",
  "type_get_class",
  "type_get_enum",
  "type_get_super_class",
  "type_instance_fields",
  "type_resolve_class",
  "type_resolve_enum",
  "typeof",
  "value_field",
]);

const removedHelpers = new Set([
  "active_record_group_count",
  "active_record_projection",
  "array_contains",
  "array_copy",
  "array_filter",
  "array_map",
  "array_push",
  "array_reverse",
  "hex",
  "html_escape",
  "html_unescape",
  "string_tools_replace",
  "string_utf16_key_value_units",
  "string_utf16_units",
  "url_decode",
  "url_encode",
]);

checkRuntimeAllowlist();
checkReflectionMetadataFreeHelpers();
checkNoRuntimeFixture();

// `-D reflaxe_ruby_prune_reflection_metadata` drops the class metadata when
// reachable raw Ruby code names only the hxruby helpers in
// RubyReflectionReach.METADATA_FREE_HELPERS. Each of them must never read
// `__hx_name`, `__hx_fields` or `__hx_ruby_names`, directly or through
// another helper of runtime/hxruby/core.rb.
function checkReflectionMetadataFreeHelpers() {
  const reachSource = readFileSync(join(root, "src", "reflaxe", "ruby", "compiler", "RubyReflectionReach.hx"), "utf8");
  const listMatch = /METADATA_FREE_HELPERS = \[([^\]]*)\]/.exec(reachSource);
  if (listMatch === null) {
    console.error("[runtime-usage] RubyReflectionReach.METADATA_FREE_HELPERS not found.");
    process.exit(1);
  }
  const allowed = [...listMatch[1].matchAll(/"([^"]+)"/g)].map((match) => match[1]);
  const bodies = new Map();
  let current = null;
  for (const line of readFileSync(join(root, "runtime", "hxruby", "core.rb"), "utf8").split("\n")) {
    const definition = /^  def (?:self\.)?([a-z_][a-z0-9_]*[?!]?)/.exec(line);
    if (definition !== null) {
      current = definition[1];
      bodies.set(current, "");
    } else if (current !== null) {
      bodies.set(current, bodies.get(current) + line + "\n");
    }
  }
  const mentions = (body, name) => new RegExp(`(?<![A-Za-z0-9_])${name.replace(/[?!]/g, "\\$&")}(?![A-Za-z0-9_?!])`).test(body);
  const readers = new Set([...bodies].filter(([, body]) => /__hx_(name|fields|ruby_names)/.test(body)).map(([name]) => name));
  for (let grew = true; grew;) {
    grew = false;
    for (const [name, body] of bodies) {
      if (!readers.has(name) && [...readers].some((reader) => mentions(body, reader))) {
        readers.add(name);
        grew = true;
      }
    }
  }
  const unknown = allowed.filter((name) => !bodies.has(name));
  const reading = allowed.filter((name) => readers.has(name));
  if (unknown.length > 0 || reading.length > 0) {
    for (const name of unknown) console.error(`[runtime-usage] METADATA_FREE_HELPERS names ${name}, which core.rb does not define.`);
    for (const name of reading) console.error(`[runtime-usage] METADATA_FREE_HELPERS names ${name}, which reads the class metadata in core.rb.`);
    process.exit(1);
  }
  checkMetadataHelperEmissions(readers);
}

// RubyReflectionReach decides from the typed tree, so it mirrors each place
// where the compiler emits a helper that reads the class metadata (and
// `HxException.wrap`, whose HxValueException message is `stringify`). A new
// or moved emission must first be judged by that analysis; then update these
// counts of `RubyRuntimeHelper.<Name>` references.
function checkMetadataHelperEmissions(readers) {
  const expected = {
    // Field reads of a structure or a Dynamic value use the same place as
    // writes (RubyPlaceLowering), so RubyCompiler names no ReflectField.
    "src/reflaxe/ruby/RubyCompiler.hx": { Stringify: 1 },
    "src/reflaxe/ruby/compiler/RubyArithmeticLowering.hx": { DynamicAdd: 1 },
    "src/reflaxe/ruby/compiler/RubyExceptionLowering.hx": { ExceptionWrap: 1 },
    // A call without a static function type looks its member up (CalledField),
    // which is a read of that member, or adapts a function value (Callable).
    // RubyReflectionReach asks RubyFunctionCalls.isUntyped about the second.
    // The read half of a compound write uses ValueField in place of the reader
    // of the same field, so the typed pattern is the one of a plain read. An
    // untyped member whose value or function the code needs (RubyValueReads)
    // uses AttributeField or FunctionField in place of ReflectField for the
    // same reason.
    "src/reflaxe/ruby/compiler/RubyPlaceLowering.hx": {
      AttributeField: 1,
      Callable: 1,
      CalledField: 1,
      FunctionField: 1,
      ReflectField: 2,
      SetField: 1,
      ValueField: 2,
    },
    "src/reflaxe/ruby/compiler/RubyValueReads.hx": { AttributeField: 1, FunctionField: 1 },
    // The static type of a structure field selects one of four helpers that
    // read the metadata alike, so RubyReflectionReach asks about the read only.
    "src/reflaxe/ruby/compiler/RubyReflectiveFieldSemantics.hx": { AttributeField: 2, FunctionField: 1, ReflectField: 2, ValueField: 2 },
    "src/reflaxe/ruby/compiler/RubySpecialCalls.hx": {
      ArrayJoin: 1,
      ReflectCallMethod: 1,
      ReflectCopy: 1,
      ReflectDeleteField: 1,
      ReflectField: 1,
      ReflectFields: 1,
      ReflectGetProperty: 1,
      ReflectHasField: 1,
      ReflectSetField: 1,
      ReflectSetProperty: 1,
      Stringify: 1,
    },
    // The text of a quotient in a view: a Float, whose text reads no metadata.
    "src/reflaxe/ruby/rails/RailsTemplateArithmetic.hx": { Stringify: 1 },
    // The text of an object in a view, and a member of an untyped value there.
    // Rails output always keeps the metadata.
    "src/reflaxe/ruby/rails/RailsTemplateExpressionLowering.hx": { CalledField: 1, Stringify: 1 },
  };
  const planPath = join("src", "reflaxe", "ruby", "ast", "RubyRuntimePlan.hx");
  const helpers = [...readFileSync(join(root, planPath), "utf8").matchAll(/var ([A-Za-z]+) = "([^"]+)";/g)]
    .filter((match) => readers.has(match[2]) || match[1] === "ExceptionWrap")
    .map((match) => match[1]);
  const actual = {};
  for (const relativeFile of listFiles(join(root, "src"))) {
    if (!relativeFile.endsWith(".hx") || relativeFile === planPath) continue;
    const source = readFileSync(join(root, relativeFile), "utf8");
    for (const helper of helpers) {
      const count = (source.match(new RegExp(`RubyRuntimeHelper\\.${helper}\\b`, "g")) ?? []).length;
      if (count > 0) (actual[relativeFile] ??= {})[helper] = count;
    }
  }
  const normalize = (table) => JSON.stringify(Object.keys(table).sort().map((file) => [file, Object.keys(table[file]).sort().map((helper) => [helper, table[file][helper]])]));
  if (normalize(actual) !== normalize(expected)) {
    console.error("[runtime-usage] The compiler emits a metadata-reading hxruby helper in a new place.");
    console.error(`expected: ${JSON.stringify(expected)}`);
    console.error(`actual:   ${JSON.stringify(actual)}`);
    console.error("Teach src/reflaxe/ruby/compiler/RubyReflectionReach.hx the typed pattern that leads there, then update the counts.");
    process.exit(1);
  }
}

function checkRuntimeAllowlist() {
  const findings = [];
  for (const relativeFile of listFiles(join(root, "src")).concat(listFiles(join(root, "std")))) {
    if (!relativeFile.endsWith(".hx")) {
      continue;
    }
    const fullPath = join(root, relativeFile);
    const source = readFileSync(fullPath, "utf8");
    collectMatches(source, /hxrubyCall\("([A-Za-z0-9_?!]+)"/g, relativeFile, findings);
    collectMatches(source, /HXRuby\.([A-Za-z0-9_?!]+)/g, relativeFile, findings);
    collectMatches(source, /HXRuby::([A-Za-z0-9_?!]+)/g, relativeFile, findings);
  }
  const violations = findings.filter((finding) => !allowedHelpers.has(finding.helper) || removedHelpers.has(finding.helper));
  if (violations.length > 0) {
    console.error("[runtime-usage] Unexpected HXRuby helper references:");
    for (const violation of violations) {
      console.error(`  ${violation.file}: ${violation.helper}`);
    }
    console.error("Add a semantic reason and update scripts/ci/runtime-usage-check.js only if the helper is strictly necessary.");
    process.exit(1);
  }
}

function collectMatches(source, regex, file, findings) {
  for (const match of source.matchAll(regex)) {
    findings.push({ file, helper: match[1] });
  }
}

function checkNoRuntimeFixture() {
  rmSync(sourceDir, { force: true, recursive: true });
  rmSync(outputDir, { force: true, recursive: true });
  mkdirSync(sourceDir, { recursive: true });
  writeFileSync(join(sourceDir, "Main.hx"), [
    "class Main {",
    "\tpublic static function main():Void {",
    "\t\tvar answer:Int = 40 + 2;",
    "\t}",
    "}",
    "",
  ].join("\n"));

  if (!compileWithFirstAvailableReflaxe()) {
    console.error("[runtime-usage] Unable to compile no-runtime fixture through Reflaxe.");
    process.exit(1);
  }

  assertMissing(join(outputDir, "hxruby", "core.rb"), "trivial output should not emit hxruby/core.rb");
  assertFileDoesNotContain(join(outputDir, "run.rb"), 'require_relative "hxruby/core"');
  for (const file of listFiles(outputDir)) {
    if (file.endsWith(".rb")) {
      assertFileDoesNotContain(join(root, file), "HXRuby.");
      assertFileDoesNotContain(join(root, file), "HXRuby::");
    }
  }

  const result = run("ruby", [join(outputDir, "run.rb")]);
  if (result.stdout !== "") {
    console.error("[runtime-usage] no-runtime fixture should not print output.");
    console.error(`actual: ${JSON.stringify(result.stdout)}`);
    process.exit(1);
  }
}

function compileWithFirstAvailableReflaxe() {
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    const result = run("haxe", [
      "-D",
      `ruby_output=${outputDir}`,
      "-D",
      "reflaxe_runtime",
      "-cp",
      join(root, "src"),
      "-cp",
      sourceDir,
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "--macro",
      "haxe.macro.Compiler.keep(\"Main\")",
      "--dce",
      "full",
      "-main",
      "Main",
    ], { allowFailure: true });
    if (result.status === 0) {
      return true;
    }
    reportHaxeFailure(result);
  }
  return false;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function assertMissing(path, message) {
  if (existsSync(path)) {
    console.error(`[runtime-usage] ${message}: ${path}`);
    process.exit(1);
  }
}

function assertFileDoesNotContain(path, needle) {
  const content = readFileSync(path, "utf8");
  if (content.includes(needle)) {
    console.error(`[runtime-usage] Unexpected ${JSON.stringify(needle)} in ${path}`);
    process.exit(1);
  }
}

function listFiles(path) {
  const out = [];
  if (!existsSync(path)) {
    return out;
  }
  for (const entry of readdirSync(path, { withFileTypes: true })) {
    const fullPath = join(path, entry.name);
    if (entry.isDirectory()) {
      out.push(...listFiles(fullPath));
    } else {
      out.push(fullPath.slice(root.length + 1));
    }
  }
  return out;
}

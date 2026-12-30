#!/usr/bin/env node

const { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } = require("node:fs");
const { dirname, join, relative, resolve, sep } = require("node:path");
const { reflaxeCandidates, spawnBounded } = require("./lib/haxe-compile");
const { unreachableRuntimeUses } = require("./lib/runtime-reach");
const { appSourcesArgs, todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");
const update = process.env.UPDATE_SNAPSHOTS === "1";

const cases = [
  // The smallest program. It pins the three files every pure-Ruby output has.
  { name: "hello_world", files: ["main.rb", "hx_loader.rb", "run.rb"] },
  { name: "core_subset", files: ["hxruby/core.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  { name: "class_members", files: ["hxruby/core.rb", "counter.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  { name: "lambda_values", files: ["hxruby/core.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  {
    // The annotated function literals and the explicit `.iterator()` loop that
    // examples/lambda_values pinned before it became a language-tour example.
    // The source is a differential fixture, so the same program is also run
    // against the Haxe interpreter.
    name: "lambda_explicit_iterator",
    sourceRoot: "test/differential/lambda_explicit_iterator",
    files: ["main.rb"],
  },
  {
    // Array.push whose value a used block, `if`, `switch`, or `try` yields
    // keeps `.length()`; every push whose value nothing reads is Ruby's plain
    // `push` (RubyValueTailLowering). The source is a differential fixture, so
    // the same program is also run against the Haxe interpreter.
    name: "array_push_value_tail",
    sourceRoot: "test/differential/array_push_value_tail",
    files: ["main.rb"],
  },
  {
    // The parameters of loop blocks, lambdas, and Ruby-owned blocks take the
    // plain Haxe name again after an earlier block or lambda that had it has
    // ended, and keep `__hx<N>` where a plain
    // name would shadow a visible local (RubyLocalNames). The source is a
    // differential fixture, so the same program is also run against the Haxe
    // interpreter.
    name: "block_parameter_names",
    sourceRoot: "test/differential/block_parameter_names",
    files: ["main.rb"],
  },
  {
    // The locals that the compiler makes in a block body, such as the block
    // value and keyword carrier of a method-value adapter, take their plain
    // names once an earlier block that had them has ended, and keep
    // `__hx<N>` where a plain name is an outer local (RubyLocalNames). The
    // source is a differential fixture, so the same program is also run
    // against the Haxe interpreter.
    name: "block_local_names",
    sourceRoot: "test/differential/block_local_names",
    files: ["main.rb"],
  },
  {
    // Array and structure switch patterns read each matched element or field
    // straight into its pattern variable, with no `g = pair[0]; a = g` pair,
    // and leave out a read that nothing uses (RubyPatternBindings). The source
    // is a differential fixture, so the same program is also run against the
    // Haxe interpreter.
    name: "array_struct_pattern_bindings",
    sourceRoot: "test/differential/array_struct_pattern_bindings",
    files: ["main.rb"],
  },
  {
    // Inline abstract constructors lower to the value they carry, with no
    // `this1` box: in initializers, expressions, statements, switch arms, and
    // at the end of a constructor that computes its value (RubyIdentityCarrier).
    // The source is a differential fixture, so the same program is also run
    // against the Haxe interpreter.
    name: "abstract_constructor_carriers",
    sourceRoot: "test/differential/abstract_constructor_carriers",
    files: ["main.rb"],
  },
  {
    // Inline abstract methods lower with the receiver in place of the
    // `this1` box when it still runs once and at the same point, also through
    // the arguments the method binds after it; a method that reads `this`
    // twice, after other code, in a loop, or in a function keeps the box
    // (RubyIdentityCarrier). The source is a differential fixture, so the
    // same program is also run against the Haxe interpreter.
    name: "abstract_method_receivers",
    sourceRoot: "test/differential/abstract_method_receivers",
    files: ["main.rb"],
  },
  { name: "enum_adt", files: ["hxruby/core.rb", "hxruby/data_define.rb", "maybe_int.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  { name: "switch_cases", files: ["hxruby/core.rb", "hxruby/data_define.rb", "color.rb", "shape.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  { name: "exception_flow", files: ["flow_error.rb", "hxruby/core.rb", "hxruby/hx_exception.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  {
    // Catch-order, native-error and rethrow shapes. These cases were in
    // examples/exception_flow before it became a language-tour example;
    // scripts/ci/exception-flow-smoke.js runs the same program.
    name: "exception_flow_regressions",
    sourceRoot: "test/fixtures/exception_flow_regressions/src_haxe",
    files: ["main.rb", "hx_loader.rb", "run.rb"],
  },
  { name: "null_safety", files: ["main.rb", "hx_loader.rb", "run.rb"] },
  // hx_math.rb is the plain-output shape of Haxe Math: a module named HxMath,
  // so that Ruby's core Math is not reopened.
  { name: "stdlib_mvp", files: ["hx_math.rb", "hxruby/core.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  {
    // Opt-in output namespace (docs/getting-started.md, "Output Namespace"):
    // every declaration and the hxruby runtime nested in `module Hx`, and only
    // the type shells that the program names. The case lists every file of
    // the output; `_GeneratedFiles.json` pins that no other file is written.
    // hxruby/core.rb is the nested runtime with its lookups rewritten
    // (RubyNamespaceRoot). scripts/ci/ruby-namespace-root-smoke.js runs it.
    name: "hello_world_namespace_root",
    sourceRoot: "examples/hello_world",
    defines: ["reflaxe_ruby_namespace_root=Hx", "reflaxe_ruby_prune_type_shells"],
    files: [
      "_GeneratedFiles.json",
      "haxe/ds/balanced_tree.rb",
      "haxe/ds/enum_value_map.rb",
      "haxe/ds/int_map.rb",
      "haxe/ds/object_map.rb",
      "haxe/ds/string_map.rb",
      "haxe/ds/tree_node.rb",
      "haxe/i_map.rb",
      "haxe/iterators/array_iterator.rb",
      "haxe/iterators/array_key_value_iterator.rb",
      "haxe/iterators/map_key_value_iterator.rb",
      "haxe/stack_item.rb",
      "hx_loader.rb",
      "hxruby/core.rb",
      "hxruby/data_define.rb",
      "int_iterator.rb",
      "main.rb",
      "ruby/native_hash.rb",
      "ruby/native_hash_entry.rb",
      "ruby/native_iterator.rb",
      "ruby/prelude.rb",
      "run.rb",
      "std.rb",
      "string_buf.rb",
      "sys.rb",
      "type.rb",
      "value_type.rb",
    ],
  },
  {
    // The same defines on the library/CLI reference project, with a nested
    // root. Pinned: the file set (80 Ruby files by default, 50 here), the
    // project's own classes, the nested exception runtime, and the entry
    // files. The std class bodies are the default ones inside the root
    // modules, as in hello_world_namespace_root.
    name: "rubyhx_cli_namespace_root",
    sourceRoot: "examples/rubyhx_cli",
    // The inline std `sys.FileSystem` calls use `__ruby__`, which the
    // strict-examples rule rejects, as in filesystem_parity.
    strictExamples: false,
    defines: ["reflaxe_ruby_namespace_root=Acme::TextReport", "reflaxe_ruby_prune_type_shells"],
    files: [
      "_GeneratedFiles.json",
      "hx_loader.rb",
      "hxruby/hx_exception.rb",
      "main.rb",
      "report_cli.rb",
      "run.rb",
      "text_analyzer.rb",
      "text_report_json.rb",
    ],
  },
  {
    // Opt-in reflection metadata (docs/getting-started.md, "Reflection
    // Metadata"): no code that can run reads `__hx_name` or `__hx_fields`,
    // so no class declares them, std classes included; the enum keeps its
    // metadata. The source is a differential fixture, so the same program is
    // also run against the Haxe interpreter, with and without the define.
    name: "reflection_metadata_pruned",
    sourceRoot: "test/differential/reflection_metadata_unused",
    defines: ["reflaxe_ruby_prune_reflection_metadata"],
    files: ["main.rb", "point.rb", "point3.rb", "shape.rb", "std.rb", "token.rb"],
  },
  {
    // The same define on a program that passes a Dynamic value to
    // Std.string: every class keeps its metadata, as in default output.
    name: "reflection_metadata_kept",
    sourceRoot: "test/differential/anon_to_string",
    defines: ["reflaxe_ruby_prune_reflection_metadata"],
    files: ["base.rb", "main.rb", "sub.rb"],
  },
  {
    // Opt-in private variables (docs/getting-started.md, "Private Variables"):
    // `protected attr_accessor` for each private instance variable, the
    // unchanged `self.x`/`other.x` accesses inside instance methods of the
    // class and its subclass, and `__send__` for the accesses Ruby would
    // refuse (a static method, @:access, @:privateAccess, an expanded inline
    // method). The source is the differential fixture, so the same program
    // is also run against the Haxe interpreter, with and without the define.
    name: "private_field_accessors",
    sourceRoot: "test/differential/private_field_access",
    defines: ["reflaxe_ruby_private_field_accessors"],
    files: ["account.rb", "auditor.rb", "main.rb", "savings.rb", "string_buf.rb"],
  },
  {
    // Opt-in private members (docs/getting-started.md, "Private Methods"):
    // `protected :name` after each private instance method, `attr_reader`
    // plus `protected attr_writer` for a `(default, null)` variable, public
    // accessor methods of a public property, and `__send__` for the calls
    // Ruby would refuse (a static method, @:access, @:privateAccess, an
    // expanded inline method, the base class on a subclass's private
    // override). The source is the differential fixture, so the same program
    // is also run against the Haxe interpreter, with and without the define.
    name: "private_members",
    sourceRoot: "test/differential/private_method_access",
    defines: ["reflaxe_ruby_private_members"],
    files: ["booster.rb", "counter.rb", "friend.rb", "main.rb", "string_buf.rb"],
  },
  {
    // The text of an Int (docs/profiles.md, "Text Of Values"): Ruby `to_s`
    // where RubyIntegerProof proves an Integer (literals, operators, .length,
    // Std.int and Math rounding, loop counters, locals with closure writes,
    // unchecked casts and ternaries of proven values, core extern calls in
    // ruby_first), HXRuby.stringify for an Int that can hold null or a Float. The source is the differential fixture, so the
    // interpreter checks the same program in both profiles.
    name: "int_text_proof",
    sourceRoot: "test/differential/int_text_proof",
    files: ["main.rb"],
  },
  {
    // The profile split for an extern method declared to return Int:
    // ruby_first prints the result with `to_s`, portable keeps
    // HXRuby.stringify so that a nil result prints null.
    name: "int_text_extern_ruby_first",
    sourceRoot: "test/differential/int_text_extern_profile",
    files: ["main.rb"],
  },
  {
    name: "int_text_extern_portable",
    sourceRoot: "test/differential/int_text_extern_profile",
    defines: ["reflaxe_ruby_profile=portable"],
    files: ["main.rb"],
  },
  {
    // The text of a String in Sys.println, Sys.print, trace, and Std.string
    // (docs/profiles.md, "Text Of Values"): a String that
    // RubyStringConcatSemantics proves to hold a value prints as it is, also
    // in the trace shell (haxe/log.rb); a String that can be null and a
    // Dynamic value keep HXRuby.stringify. ruby_first prints with `puts`, and
    // portable with `print(text, "\n")` unless the text cannot end in a
    // newline. The source is the differential fixture, so the interpreter
    // checks the same program in both profiles.
    name: "println_string_text_ruby_first",
    sourceRoot: "test/differential/println_string_text",
    files: ["main.rb", "haxe/log.rb"],
  },
  {
    name: "println_string_text_portable",
    sourceRoot: "test/differential/println_string_text",
    defines: ["reflaxe_ruby_profile=portable"],
    files: ["main.rb", "haxe/log.rb"],
  },
  {
    // Array.toString already returns Haxe text. With the define, each profile
    // keeps the receiver check and the inner conversion. A user method can
    // still return null. stdlib_mvp pins the default nested conversion.
    name: "array_to_string_text_ruby_first",
    sourceRoot: "test/differential/array_to_string_text",
    defines: ["reflaxe_ruby_single_array_stringify"],
    files: ["main.rb"],
  },
  {
    name: "array_to_string_text_portable",
    sourceRoot: "test/differential/array_to_string_text",
    defines: ["reflaxe_ruby_profile=portable", "reflaxe_ruby_single_array_stringify"],
    files: ["main.rb"],
  },
  {
    // String.toString: a call is Ruby `String#to_str`, which returns the
    // receiver and raises NoMethodError for nil as the other String methods
    // do, and a method value is `method(:to_str)`. An untyped receiver keeps
    // the Dynamic lowering. The source is the differential fixture, so the
    // interpreter checks the same program in both profiles.
    name: "string_to_string",
    sourceRoot: "test/differential/string_to_string",
    files: ["main.rb"],
  },
  {
    // Compile-time-only types (`@:rubyNoEmit`) in the positions that need no
    // Ruby constant (haxe_ruby-jlqg.70): type annotations, typed null class
    // and enum references, unchecked casts, a checked cast that the static
    // type proves, inline members, and a macro. The Ruby names none of them.
    // test/fixtures/negative/erased_types owns the runtime
    // uses, which are compile errors. The source is the differential fixture,
    // so the interpreter checks the same program.
    name: "compile_time_only_type_uses",
    sourceRoot: "test/differential/compile_time_only_type_uses",
    files: ["main.rb"],
  },
  {
    // Method values of core members (haxe_ruby-jlqg.90): a member whose call
    // is one Ruby method on the receiver is that method bound to the receiver
    // (`s.method(:upcase)`, `a.method(:include?)`, and `a.method(:join)` in
    // ruby_first only); any other member is a lambda around its call, made in
    // `receiver.then { |string| ... }` so the receiver is evaluated once when
    // the value is taken, and kept by `HXRuby.method_value` for
    // Reflect.compareMethods. A structure that a String or an Array can satisfy
    // and an untyped value read their members with `HXRuby.reflect_field`, and
    // a call of an untyped member with `HXRuby.called_field`. The
    // source is the differential fixture, so the interpreter checks the same
    // program in both profiles.
    name: "core_method_values",
    sourceRoot: "test/differential/core_method_values",
    files: ["main.rb"],
  },
  {
    name: "core_method_values_portable",
    sourceRoot: "test/differential/core_method_values",
    defines: ["reflaxe_ruby_profile=portable"],
    files: ["main.rb"],
  },
  {
    // Generated shape of the std classes whose behavior test:runtime-parity
    // checks: the mutable-String StringBuf, the Sys method bodies behind
    // function values, and the linear EReg.split/map scan.
    name: "runtime_parity",
    sourceRoot: "test/runtime_parity/src_haxe",
    strictExamples: false,
    files: ["e_reg.rb", "main.rb", "std.rb", "string_buf.rb", "sys.rb"],
  },
  {
    // Method values retain the inline bodies and defaults without a facade class.
    name: "sys_method_values",
    sourceRoot: "test/differential/sys_method_values",
    strictExamples: false,
    files: ["main.rb", "sys/file_system.rb", "sys/io/file.rb"],
  },
  {
    name: "filesystem_parity",
    sourceRoot: "test/filesystem_parity/src_haxe",
    strictExamples: false,
    files: [
      "hx_date.rb",
      "main.rb",
      "main/filesystem_parity_assert.rb",
      "hx_loader.rb",
      "run.rb",
      "sys/io/file_input.rb",
      "sys/io/file_output.rb",
      "sys/io/file_seek.rb",
    ],
  },
  {
    // Sorted, de-duplicated `require` lines from `@:rubyRequire` metadata.
    // scripts/ci/require-registry-smoke.js runs the same program.
    name: "require_registry",
    sourceRoot: "test/fixtures/require_registry",
    files: ["hxruby/core.rb", "main.rb", "hx_loader.rb", "run.rb"],
  },
  // Generated shapes for the wrong-code regressions that
  // scripts/ci/core-subset-smoke.js also runs against the Haxe interpreter.
  {
    name: "core_semantics",
    sourceRoot: "test/core_semantics/src_haxe",
    files: [
      "anon_field_cases.rb",
      "do_while_cases.rb",
      "equality_cases.rb",
      "function_field_cases.rb",
      "function_field_holder.rb",
      "hygiene_cases.rb",
      "increment_cases.rb",
      "index_and_cast_cases.rb",
      "loop_capture_cases.rb",
      "loop_switch_cases.rb",
      "main.rb",
      "string_concat_cases.rb",
    ],
  },
  {
    // The helpers that read a structure field, chosen from its static type
    // (RubyReflectiveFieldSemantics.reader): `value_field`, `attribute_field`
    // for Dynamic and type parameters, `function_field` for a function, and
    // `reflect_field` for an untyped member that stays a function. An untyped
    // call uses `called_field`. The source is the differential fixture.
    name: "structure_reads_of_objects",
    sourceRoot: "test/differential/structure_reads_of_objects",
    files: ["main.rb"],
  },
  {
    // Members of an untyped value (RubyValueReads): `attribute_field` where the
    // code needs the value (an operator, a condition, a known type, text), and
    // `reflect_field` where it keeps the member or passes it on. The source is
    // the differential fixture.
    name: "untyped_value_reads",
    sourceRoot: "test/differential/untyped_value_reads",
    files: ["main.rb"],
  },
  {
    // A call without a static function type asks for a function that accepts the
    // number of arguments (RubyFunctionCalls): `HXRuby.called_field` for a
    // member and `HXRuby.callable` for a value. A typed call stays `.call(...)`.
    // The source is the differential fixture.
    name: "untyped_call_arguments",
    sourceRoot: "test/differential/untyped_call_arguments",
    files: ["main.rb"],
  },
  {
    // A method of a structure type in a program with an object literal that fits
    // the type: `HXRuby.method_receiver(value, "hasNext").has_next()`. Without
    // such a literal the call is direct; the other cases show that. The source
    // is the differential fixture.
    name: "structure_method_literals",
    sourceRoot: "test/differential/structure_method_literals",
    files: ["main.rb"],
  },
  {
    // Structure field reads and writes (RubyStructureFieldAccess, docs/profiles.md
    // "Fields Of A Structure"). By default every structure field is
    // `HXRuby.value_field`/`HXRuby.set_field`, which also find the Symbol
    // keys of a Hash from Ruby code. The source is the differential fixture,
    // so the same program is also run against the Haxe interpreter.
    name: "typedef_field_reads",
    sourceRoot: "test/differential/typedef_field_reads",
    files: ["main.rb"],
  },
  {
    // The same program with the opt-in define: a structure that only an object
    // literal can make is a String-key Hash index (`draft["title"]`, also after
    // an enum pattern binds it); a structure that a class instance, a class
    // value, a runtime key-value entry, or a Dynamic value can be keeps the
    // helpers. The differential lane runs the fixture with the define too.
    name: "typedef_field_reads_string_keys",
    sourceRoot: "test/differential/typedef_field_reads",
    defines: ["reflaxe_ruby_string_key_structures"],
    files: ["main.rb"],
  },
  {
    // Static initialization order (RubyStaticInitOrder). The source is the
    // differential fixture, so the same program is also run against the Haxe
    // interpreter. Pinned shapes: a typed require, initializers moved below
    // the methods, deferred initializers, the hx_loader.rb load order, the
    // thin run.rb, the main.rb guard that hands a script run to run.rb, and a
    // nested private enum required inside the class body (machine.rb, gear.rb).
    name: "static_init_order",
    sourceRoot: "test/differential/area_static_init",
    files: ["cyc_a.rb", "cyc_b.rb", "deep.rb", "early.rb", "hx_loader.rb", "machine.rb", "main.rb", "nested/helper.rb", "pair.rb", "pkg/gear.rb", "pkg/util.rb", "run.rb", "selfie.rb", "shapes.rb", "z_base.rb"],
  },
  {
    // Private types whose class has a superclass: a private base class and its
    // siblings in a module beside the class (zoo/dog_private), a private
    // interface that the class body requires (kennel.rb), and a class file that
    // hands over to the loader (station.rb). test:ruby-loader requires them first.
    name: "private_type_loading",
    sourceRoot: "test/differential/private_type_loading",
    files: ["hx_loader.rb", "main.rb", "station.rb", "taken.rb", "zoo/dog.rb", "zoo/dog_private/animal.rb", "zoo/kennel.rb"],
  },
  {
    name: "private_type_loading_rails",
    sourceRoot: "test/differential/private_type_loading",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/lib/railshx/generated/plan.rb",
      "app/lib/railshx/generated/plan/first_step.rb",
      "app/lib/railshx/generated/plan/step.rb",
      "app/lib/railshx/generated/station.rb",
      "app/lib/railshx/generated/zoo/dog.rb",
      "app/lib/railshx/generated/zoo/kennel.rb",
      "run.rb",
    ],
  },
  {
    // `static function __init__`: after the static variables, with only the
    // code of its class, and in a class without static variables.
    name: "class_init_order",
    sourceRoot: "test/differential/class_init_order",
    files: ["alpha.rb", "bare.rb", "hx_loader.rb", "main.rb", "meter.rb", "shape.rb", "sub.rb", "yak.rb"],
  },
  {
    // Rails output: the classes that only `__init__` needs are required in the
    // class body, above the call.
    name: "class_init_rails",
    sourceRoot: "test/fixtures/rails_autoload/class_init",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/lib/railshx/generated/a.rb", "app/lib/railshx/generated/b.rb", "app/lib/railshx/generated/base.rb"],
  },
  {
    // The loader registers classes that a static initializer can reach only
    // through an interface or an override.
    name: "static_init_dispatch",
    sourceRoot: "test/differential/static_init_dispatch",
    files: ["alpha.rb", "hx_loader.rb"],
  },
  {
    // Names that Zeitwerk cannot derive: the initializer, and a model named
    // like a Ruby constant.
    name: "rails_constant_names",
    sourceRoot: "test/fixtures/rails_constant_names/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/jobs/interrupt.rb", "app/lib/railshx/generated/signal.rb", "app/models/process.rb", "app/models/process/step.rb", "config/initializers/railshx_constant_names.rb"],
  },
  {
    // Forty chained String calls. Lowering the receiver more than once per
    // link makes this case exponential, so a regression stops the lane with a
    // CI timeout. The lane has no wall-clock assertion on purpose.
    name: "string_call_chain",
    sourceRoot: "test/string_call_chain/src_haxe",
    files: ["main.rb"],
  },
  {
    // Sixteen chained `pop()` calls on a nested Array. No special-call matcher
    // claims `pop`, so a matcher that lowers the receiver before it declines
    // makes this case exponential (RubySpecialCalls); a regression stops the
    // lane with a CI timeout. The lane has no wall-clock assertion on purpose.
    name: "array_call_chain",
    sourceRoot: "test/array_call_chain/src_haxe",
    files: ["main.rb"],
  },
  {
    name: "dir_facade",
    sourceRoot: "test/dir_facade/src_haxe",
    files: ["main.rb", "hx_loader.rb", "run.rb"],
  },
  {
    name: "fileutils_facade",
    sourceRoot: "test/fileutils_facade/src_haxe",
    files: ["main.rb", "hx_loader.rb", "run.rb"],
  },
  {
    name: "tempfile_facade",
    sourceRoot: "test/tempfile_facade/src_haxe",
    files: ["main.rb", "hx_loader.rb", "run.rb"],
  },
  {
    name: "ruby_owned_blocks",
    sourceRoot: "test/ruby_owned_blocks/src_haxe",
    files: [
      "block_concern.rb",
      "block_constructed.rb",
      "block_module.rb",
      "concern_receiver.rb",
      "hxruby/core.rb",
      "hxruby/hx_exception.rb",
      "main.rb",
      "module_receiver.rb",
      "owned_blocks.rb",
      "hx_loader.rb",
      "run.rb",
    ],
  },
  {
    name: "ruby_keyword_rest",
    sourceRoot: "test/ruby_keyword_rest/src_haxe",
    files: [
      "hxruby/core.rb",
      "hxruby/data_define.rb",
      "keyword_constructed.rb",
      "keyword_shapes.rb",
      "main.rb",
      "rest_shapes.rb",
      "hx_loader.rb",
      "run.rb",
    ],
  },
  {
    name: "ruby_callable_inheritance",
    sourceRoot: "test/ruby_callable_inheritance/src_haxe",
    files: [
      "block_api.rb",
      "block_base.rb",
      "block_child.rb",
      "callable_concern.rb",
      "callable_module.rb",
      "concern_callable_receiver.rb",
      "hxruby/core.rb",
      "interface_worker.rb",
      "keyword_base.rb",
      "keyword_child.rb",
      "main.rb",
      "module_callable_receiver.rb",
      "native_block_base.rb",
      "native_block_child.rb",
      "hx_loader.rb",
      "run.rb",
      "static_callables.rb",
      "worker_factory.rb",
    ],
  },
  {
    name: "ruby_callable_abi",
    dceFull: true,
    files: ["callable_api.rb", "main.rb", "hx_loader.rb", "run.rb"],
  },
  // Std facade, library extern and app-owned extern call shapes (keywords,
  // blocks, symbols, method values). It absorbed the native_mapping and
  // ruby_call_shapes cases; scripts/ci/ruby-interop-smoke.js runs it.
  { name: "ruby_interop", files: ["hxruby/core.rb", "main.rb", "hx_loader.rb", "run.rb"] },
  {
    name: "ruby_extensions",
    files: [
      "hxruby/core.rb",
      "haxe_authored_class_methods.rb",
      "haxe_authored_decorated.rb",
      "haxe_module_post.rb",
      "haxe_only_library.rb",
      "haxe_owned_post.rb",
      "haxe_raw_backed_post.rb",
      "main.rb",
      "hx_loader.rb",
      "run.rb",
    ],
  },
	  {
	    name: "rails_autoload",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/lib/railshx/generated/admin/todo_defaults.rb",
	      "app/lib/railshx/generated/admin/todo_item.rb",
	      "app/lib/railshx/generated/admin/trackable.rb",
	      "app/lib/railshx/generated/main.rb",
	      "app/lib/railshx/generated/rules/title_rules.rb",
	      "app/lib/railshx/generated/rules/words.rb",
	      "app/lib/railshx/runtime/hxruby/core.rb",
	      "run.rb",
	    ],
	  },
  {
	    name: "active_record_model",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/models/audit_log.rb",
	      "app/models/todo.rb",
	      "app/models/user.rb",
	      "app/lib/railshx/generated/main.rb",
	      "app/lib/railshx/runtime/hxruby/core.rb",
	      "app/lib/railshx/runtime/hxruby/maps.rb",
	      "config/initializers/hxruby_active_record_maps.rb",
	      "run.rb",
	      // The list of all files, so an extra file (an autoload initializer, a legacy app/haxe_gen tree) fails.
	      "_GeneratedFiles.json",
	    ],
	  },
  {
    // Models that compile next to the mistakes in test/fixtures/negative/rails_models:
    // associations to a Rails-owned extern model, a model with query_constraints
    // (Rails then derives a composite key, so an explicit foreign_key stays), static
    // variables with free names, a constructor that only calls super (no `initialize`
    // in Ruby) and one that only holds an initial value, the after_*_commit callbacks,
    // and a model without columns.
    name: "rails_model_shapes",
    sourceRoot: "test/fixtures/rails_model_shapes/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/models/columnless_note.rb",
      "app/models/draft.rb",
      "app/models/guarded_note.rb",
      "app/models/note.rb",
      "app/models/report.rb",
      "app/models/tier.rb",
      "app/lib/railshx/generated/main.rb",
      "_GeneratedFiles.json",
    ],
  },
  {
    // Rails scopes with default and optional arguments, and scope bodies of
    // more than one statement (haxe_ruby-jlqg.36). `test:active-record-model`
    // runs the same scopes against ActiveRecord.
    name: "rails_scope_arguments",
    sourceRoot: "test/fixtures/active_record_result_runtime",
    extraClassPaths: ["examples/active_record_model"],
    includePackages: ["models"],
    defines: ["reflaxe_ruby_rails"],
    files: ["app/models/note.rb"],
  },
  {
	    name: "action_controller_params",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/controllers/todos_controller.rb",
	      "app/lib/railshx/generated/main.rb",
	      "app/lib/railshx/runtime/hxruby/core.rb",
	      "app/models/todo.rb",
	      "test/generated/controllers/status_assertion_haxe_test.rb",
	      "run.rb",
	    ],
	  },
  {
    name: "action_mailer",
    defines: ["reflaxe_ruby_rails"],
	    includePackages: ["previews"],
	    files: [
	      "app/mailers/user_mailer.rb",
	      "app/views/mailers/user_mailer/welcome.html.erb",
	      "app/views/mailers/user_mailer/welcome.text.erb",
	      "test/mailers/previews/user_mailer_preview.rb",
	      "app/lib/railshx/generated/main.rb",
	      "run.rb",
	    ],
	  },
  {
	    name: "active_job",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/jobs/discard_probe_job.rb",
	      "app/jobs/retry_probe_job.rb",
	      "app/jobs/send_welcome_email_job.rb",
	      "app/lib/railshx/generated/main.rb",
	      "app/lib/railshx/runtime/hxruby/core.rb",
	      "app/lib/railshx/runtime/hxruby/hx_exception.rb",
	      "app/lib/railshx/runtime/haxe_std/haxe/log.rb",
	      "config/initializers/railshx_haxe_std.rb",
	      "run.rb",
	    ],
	  },
  {
	    name: "active_storage",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/models/profile.rb",
	      "app/views/profiles/_upload_form.html.erb",
	      "app/lib/railshx/generated/main.rb",
	      "run.rb",
	    ],
	  },
  {
	    name: "action_cable",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/channels/application_cable/connection.rb",
	      "app/channels/todos_channel.rb",
	      "app/lib/railshx/generated/main.rb",
	      "run.rb",
	    ],
	  },
  {
	    name: "components",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/lib/railshx/generated/main.rb",
	      "app/views/components/_card.html.erb",
	      "app/views/components/show.html.erb",
	      "run.rb",
	    ],
	  },
  {
	    name: "turbo_streams",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/lib/railshx/generated/main.rb",
	      "app/views/todos/_todo.html.erb",
	      "run.rb",
	    ],
	  },
  {
	    name: "instrumentation",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/lib/railshx/generated/main.rb",
	      "app/lib/railshx/runtime/hxruby/core.rb",
	      "run.rb",
	    ],
	  },
  {
    name: "engine_plugin",
    defines: ["reflaxe_ruby_rails", "reflaxe_ruby_rails_output_root=engines/blog/app/haxe_gen"],
    files: [
      "engines/blog/app/haxe_gen/blog_engine/services/engine_greeting.rb",
      "engines/blog/app/haxe_gen/hxruby/core.rb",
      "engines/blog/app/haxe_gen/main.rb",
      "config/initializers/hxruby_autoload.rb",
      "run.rb",
    ],
  },
  {
	    name: "rails_interop_app",
	    defines: ["reflaxe_ruby_rails"],
	    files: [
	      "app/controllers/mixed_controller.rb",
	      "app/controllers/products_controller.rb",
	      "app/lib/railshx/generated/services/typed_stats.rb",
	      "app/lib/railshx/runtime/hxruby/core.rb",
	      "app/views/layouts/application.html.erb",
	      "app/views/mixed/haxe_shell.html.erb",
	      "app/views/typed_widgets/_summary.html.erb",
	      "run.rb",
	    ],
	  },
  {
    // Haxe controller and HHX view over Rails-owned models (`@:railsModel
    // extern class`). No app/models file is emitted; the generated Ruby names
    // the Rails classes. scripts/ci/rails-owned-model-smoke.js checks that an
    // existing app/models/post.rb is neither changed nor claimed.
    name: "rails_owned_model",
    sourceRoot: "test/fixtures/rails_owned_model/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/controllers/post_reports_controller.rb",
      "app/views/post_reports/index.html.erb",
      "run.rb",
    ],
  },
  {
    // Typed association traversal: `post.author.name`, a typed `has_many`
    // relation, `Null<T>` readers for an optional `belongs_to` and a
    // `has_one`, `<for>` over a relation, and a Haxe `for` over a relation
    // (`relation.each do |post|`, with `next`, `break` and `return`).
    // scripts/ci/rails-association-traversal-smoke.js owns the negative fixtures.
    name: "rails_association_traversal",
    sourceRoot: "test/fixtures/rails_association_traversal/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/controllers/author_reports_controller.rb",
      "app/views/author_reports/index.html.erb",
      "app/models/author.rb",
      "app/models/post.rb",
      "app/models/profile.rb",
      "app/lib/railshx/generated/reports/post_digest.rb",
    ],
  },
  {
    // Association options: `counter_cache`, `touch`, `primary_key`, and a
    // polymorphic association, whose id and type columns are one
    // `t.references ..., polymorphic: true` in the model-derived migration.
    // scripts/ci/rails-association-options-smoke.js owns the negative cases
    // and the database run.
    name: "rails_association_options",
    sourceRoot: "test/fixtures/rails_association_options/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/models/author.rb",
      "app/models/comment.rb",
      "app/models/photo.rb",
      "app/models/post.rb",
      "app/lib/railshx/generated/reports/comment_digest.rb",
      "db/migrate/20260301000000_create_library.rb",
    ],
  },
  {
    // Typed queries over more than one model: joined columns and orders, left
    // joins, grouped and total aggregates, enum map keys, subqueries, and a
    // typed StaleObjectError. scripts/ci/rails-typed-queries-smoke.js owns the
    // negative cases and the database run.
    name: "rails_typed_queries",
    sourceRoot: "test/fixtures/rails_typed_queries/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/lib/railshx/generated/reports/invoice_report.rb",
      "app/lib/railshx/generated/reports/revenue_report.rb",
    ],
  },
  {
    // <select>, radio buttons, and check boxes over rows, groups, enums, and
    // lists (haxe_ruby-5ef1.73). scripts/ci/rails-form-choices-smoke.js renders
    // the forms in Rails and posts them back.
    name: "rails_form_choices",
    sourceRoot: "test/fixtures/rails_form_choices/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/regions/_form.html.erb",
      "app/views/regions/_list.html.erb",
      "app/views/trips/_details.html.erb",
      "app/views/trips/_form.html.erb",
      "app/views/trips/_inputs.html.erb",
      "app/views/trips/new.html.erb",
    ],
  },
  {
    // Foreign keys that Rails cannot derive from the association name, a
    // backfill, and an old migration of a renamed column (haxe_ruby-w7fn.5,
    // haxe_ruby-5ef1.25). scripts/ci/rails-migration-keys-smoke.js owns the
    // negative cases and the database run.
    name: "rails_migration_keys",
    sourceRoot: "test/fixtures/rails_migration_keys/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "db/migrate/20260401000000_create_blog.rb",
      "db/migrate/20260401000002_index_note_titles.rb",
      "db/migrate/20260401000004_add_body_to_notes.rb",
      "db/migrate/20260401000005_name_owner_foreign_key.rb",
    ],
  },
  {
    // Every migration operation, and the migrations that compile next to the
    // mistakes in test/fixtures/negative/rails_migrations. test:rails-integration
    // runs the two files with exact removals and an irreversible step in Rails.
    name: "rails_migration_operations",
    sourceRoot: "test/fixtures/rails_migration_operations/src_haxe",
    extraClassPaths: ["examples/todoapp_rails/src"],
    defines: ["reflaxe_ruby_rails"],
    files: [
      "db/migrate/20260101000009_create_visits.rb",
      "db/migrate/20260101000012_external_table_migration.rb",
      "db/migrate/20260101000013_drop_table_migration.rb",
      "db/migrate/20260101000014_snapshot_operations_migration.rb",
      "db/migrate/20260101000016_historical_add_column_migration.rb",
      "db/migrate/20260101000044_exact_removal_contract_migration.rb",
      "db/migrate/20260101000045_irreversible_contract_migration.rb",
    ],
  },
  {
    // The typed Action View helpers: each one as a call and as an HHX tag.
    name: "rails_view_helpers",
    sourceRoot: "test/fixtures/rails_view_helpers/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/views/todos/checked_attrs.html.erb"],
  },
  {
    // Fields of structure-typed locals (haxe_ruby-5ef1.55): each read in ERB is
    // a method call, because the value can be a model or another Ruby object.
    // scripts/ci/component-smoke.js renders both cases in Rails and owns RHX2034.
    name: "rails_structure_locals",
    sourceRoot: "test/fixtures/rails_structure_locals/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: ["app/views/trips/_traveler.html.erb", "app/views/trips/_trip.html.erb", "app/views/trips/_uncertain.html.erb"],
  },
  {
    // The opt-in mode of docs/profiles.md, "Fields Of A Structure": a structure
    // that only an object literal can make is indexed in ERB too, and the
    // renders in `literal` pass such literals. `_traveler` keeps the method call,
    // because a class has its field.
    name: "rails_structure_locals_string_keys",
    sourceRoot: "test/fixtures/rails_structure_locals/src_haxe",
    extraClassPaths: ["test/fixtures/rails_structure_locals/literal"],
    defines: ["reflaxe_ruby_rails", "reflaxe_ruby_string_key_structures"],
    includePackages: ["views"],
    files: [
      "app/views/trips/_literal_parent.html.erb",
      "app/views/trips/_traveler.html.erb",
      "app/views/trips/_trip.html.erb",
      "app/views/trips/_trip_slot.html.erb",
      "app/views/trips/_uncertain.html.erb",
    ],
  },
  {
    // String and Array members in HHX expressions (haxe_ruby-5ef1.56): a view
    // prints the Ruby of ordinary code (`upcase`, not `to_upper_case`), and a
    // member whose Ruby call is the same keeps it (`_direct`). Only views use
    // the HXRuby helpers here, so the initializer must load them.
    // scripts/ci/component-smoke.js renders these views in Rails.
    name: "rails_view_core_members",
    sourceRoot: "test/fixtures/rails_view_core_members/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/members/_arrays.html.erb",
      "app/views/members/_direct.html.erb",
      "app/views/members/_strings.html.erb",
      "app/views/members/_tag.html.erb",
      "config/initializers/railshx_haxe_std.rb",
    ],
  },
  {
    // Operators in HHX expressions (haxe_ruby-5ef1.58): the ERB keeps the
    // grouping of the Haxe tree in guards, values, attributes, loops, helper
    // arguments, and partial locals. `_plain` has the shapes that need no
    // parentheses in Ruby. scripts/ci/component-smoke.js renders these views in
    // Rails and compares generated operator trees with the Haxe interpreter.
    name: "rails_view_grouping",
    sourceRoot: "test/fixtures/rails_view_grouping/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/grouping/_guards.html.erb",
      "app/views/grouping/_notice.html.erb",
      "app/views/grouping/_plain.html.erb",
      "app/views/grouping/_values.html.erb",
    ],
  },
  {
    // Arithmetic in HHX expressions (haxe_ruby-5ef1.59): the value of ordinary
    // code, with the Haxe text of a quotient. `_plain` was right before and keeps
    // the Ruby operators. `_helpers` has view-local helpers in nested ternaries,
    // blocks, and lambdas (haxe_ruby-5ef1.61). scripts/ci/component-smoke.js
    // renders these views in Rails.
    name: "rails_view_arithmetic",
    sourceRoot: "test/fixtures/rails_view_arithmetic/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/arithmetic/_helpers.html.erb",
      "app/views/arithmetic/_modulo.html.erb",
      "app/views/arithmetic/_plain.html.erb",
      "app/views/arithmetic/_share.html.erb",
      "app/views/arithmetic/_values.html.erb",
      "config/initializers/railshx_haxe_std.rb",
    ],
  },
  {
    // Views that printed a wrong value without an error (haxe_ruby-5ef1.60, .62,
    // .63, and .64): core members, Float literals, objects, equality, white space
    // in labels, helper arguments with an effect, static fields, and state
    // changes (`_state`, with the warning RHX2037). `Std.isOfType(x, Int)` keeps
    // the module `Int`. `_defaults` shows the default arguments of view helpers
    // (haxe_ruby-5ef1.67): an argument that cannot be null gets no check. `_same`
    // shows values that a view and ordinary code must share (haxe_ruby-5ef1.64):
    // a Float that holds an Integer, a negative index, String order, and a call
    // of an application function that must run once. scripts/ci/component-smoke.js renders these views in Rails.
    name: "rails_view_values",
    sourceRoot: "test/fixtures/rails_view_values/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/values/_defaults.html.erb",
      "app/views/values/_helpers.html.erb",
      "app/views/values/_labels.html.erb",
      "app/views/values/_same.html.erb",
      "app/views/values/_state.html.erb",
      "app/views/values/_values.html.erb",
      "config/initializers/railshx_haxe_std.rb",
    ],
  },
  {
    // Inline functions and enum constructors in view expressions
    // (haxe_ruby-fj0j.21 and .26). scripts/ci/component-smoke.js renders these
    // views in Rails and compares them with the Haxe interpreter.
    name: "rails_view_inline_values",
    sourceRoot: "test/fixtures/rails_view_inline_values/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/inline/_enums.html.erb",
      "app/views/inline/_functions.html.erb",
    ],
  },
  {
    // Literal text in raw-text elements such as `<script>`, which must stay text
    // for ERB and must reach the browser unchanged (haxe_ruby-fj0j.14 and .22).
    // scripts/ci/component-smoke.js renders these views in Rails.
    name: "rails_view_raw_text",
    sourceRoot: "test/fixtures/rails_view_raw_text/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/views/raw/_markup.html.erb",
      "app/views/raw/_nodes.html.erb",
    ],
  },
  {
    name: "rails_routes_dsl",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "config/routes.rb",
      ".railshx/routes.haxe.json",
      // Both PostsController classes: the namespaced one must own its own file.
      "app/controllers/posts_controller.rb",
      "app/controllers/admin/posts_controller.rb",
    ],
  },
  {
    // A Rails app whose controllers, model, job, mailer and preview are namespaced
    // (`Admin::ReportsController`, `Billing::Invoice`, `Billing::ReceiptMailerPreview`).
    // The form, `requirePermit` and the Haxe-authored test use Rails' param key
    // for `Billing::Invoice`, `billing_invoice`. `InvoicesController.newAction`
    // (`@:native("new")`) must emit `def new`, not be taken for the constructor.
    // scripts/ci/rails-namespaces.js (run by test:rails-integration) boots this
    // output in Rails with Zeitwerk and runs its tests.
    name: "rails_namespaces",
    sourceRoot: "test/fixtures/rails_namespaces/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/controllers/admin/reports_controller.rb",
      "app/controllers/billing/invoices_controller.rb",
      "app/controllers/reporting/exports_controller.rb",
      "app/jobs/reporting/application_job.rb",
      "app/jobs/reporting/export_job.rb",
      "app/models/billing/invoice.rb",
      "app/jobs/billing/settle_invoice_job.rb",
      "app/views/billing/invoices/index.html.erb",
      "app/views/billing/invoices/new.html.erb",
      "app/mailers/billing/receipt_mailer.rb",
      "app/views/billing/receipt_mailer/paid.html.erb",
      "app/views/billing/receipt_mailer/paid.text.erb",
      "config/routes.rb",
      "db/migrate/20260201000000_create_invoices.rb",
      "test/generated/controllers/billing_invoices_haxe_request_test.rb",
      "test/mailers/previews/billing/receipt_mailer_preview.rb",
      "test/mailers/previews/sample_preview.rb",
    ],
  },
  {
    // `redirect`, `shallow` and `concern`. scripts/ci/rails-route-forms.js
    // (test:rails-route-forms) runs the output in Rails.
    name: "rails_route_forms",
    sourceRoot: "test/fixtures/rails_route_forms/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["config/routes.rb", ".railshx/routes.haxe.json"],
  },
  {
    // Cached values and cached parts of a page. scripts/ci/rails-cache.js
    // (test:rails-cache) runs the output in Rails.
    name: "rails_cache",
    sourceRoot: "test/fixtures/rails_cache/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/lib/railshx/generated/stats/board_stats.rb", "app/views/boards/_card.html.erb", "app/views/boards/index.html.erb"],
  },
  {
    // The list of the extern models that the task hxruby:models compares with the app.
    // scripts/ci/rails-owned-models.js (test:rails-owned-models) runs the task.
    name: "rails_owned_models",
    sourceRoot: "test/fixtures/rails_owned_models/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [".railshx/models.haxe.json"],
  },
  {
    // JSON responses and request bodies whose shape is a typedef. scripts/ci/rails-json.js
    // (test:rails-json) runs the output in Rails, and gives it to a Haxe client.
    name: "rails_json",
    sourceRoot: "test/fixtures/rails_json/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/controllers/orders_controller.rb",
      "app/controllers/projects_controller.rb",
      "app/lib/railshx/generated/rails_hx_json_body.rb",
      "app/lib/railshx/generated/rails_hx_json_pagination.rb",
      "app/lib/railshx/generated/reports/project_report.rb",
    ],
  },
  {
    // The texts of two locale files: a view, a controller, one in a namespace, a
    // mailer, and a class where `self` has no `t`. scripts/ci/rails-translations.js
    // (test:translations) proves that `i18n/Texts.hx` is current and runs the
    // output in Rails.
    name: "rails_translations",
    sourceRoot: "test/fixtures/rails_translations/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/controllers/admin/notes_controller.rb",
      "app/controllers/application_controller.rb",
      "app/controllers/notes_controller.rb",
      "app/lib/railshx/generated/reports/note_report.rb",
      "app/mailers/note_mailer.rb",
      "app/views/note_mailer/created.html.erb",
      "app/views/note_mailer/created.text.erb",
      "app/views/notes/index.html.erb",
    ],
  },
  {
    // A controller whose private Haxe methods are reached from receivers that
    // are not `self` (haxe_ruby-fj0j.41): the `private` section, and the
    // `__send__` calls of a static method, a public property with a private
    // getter, and `@:privateAccess`. test:action-controller-params runs it in Rails.
    name: "rails_private_actions",
    sourceRoot: "test/fixtures/rails_private_actions/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/controllers/reports_controller.rb", "app/lib/railshx/generated/support/report_labels.rb"],
  },
  {
    // The controller calls that take String names: `PermitSpec.nested` with a
    // runtime key and `redirectToOptions`. The example uses typed names.
    // test:action-controller-params runs it in Rails.
    name: "rails_low_level_controller",
    sourceRoot: "test/fixtures/rails_low_level_controller/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/controllers/low_level_controller.rb"],
  },
  {
    // An app without a main class: `AppSources.include` compiles a controller
    // and a class that nothing refers to, and leaves out `client`. The
    // controller has the short forms `renderView`, `permit` and
    // `params().route(...)`, with a nested route and a UUID key.
    name: "rails_short_forms",
    sourceRoot: "test/fixtures/rails_short_forms/src_haxe",
    entry: appSourcesArgs(join(root, "test", "fixtures", "rails_short_forms", "src_haxe"), ["client"]),
    defines: ["reflaxe_ruby_rails", "railshx_strict_required_filters", "reflaxe_ruby_strict_types"],
    files: [
      "app/controllers/documents_controller.rb",
      "app/lib/railshx/generated/rules/page_rule.rb",
      "app/models/document.rb",
      "app/models/folder.rb",
      "app/views/documents/empty.html.erb",
      "app/views/documents/show.html.erb",
      "app/views/layouts/plain.html.erb",
      "config/routes.rb",
    ],
  },
  {
    // A channel whose public Haxe lifecycle callbacks `subscribed` and
    // `unsubscribed` (also one named with `@:native`) are below the Ruby
    // `private` line, so a client cannot perform them (haxe_ruby-fj0j.42),
    // and the `__send__` call of a static method. test:action-cable runs it in Rails.
    name: "rails_channel_callbacks",
    sourceRoot: "test/fixtures/rails_channel_callbacks/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/channels/application_channel.rb", "app/channels/room_presence_channel.rb", "app/channels/presence_channel.rb"],
  },
  {
    // The private Haxe instance variables of a channel, a controller, and a
    // mailer (haxe_ruby-fj0j.43): their accessors are below the Ruby
    // `private` line, a public variable with a private writer gets
    // `attr_reader` and a private `attr_writer`, and an access on a receiver
    // that is not `self` uses `__send__`. The job and the connection keep the
    // public accessors of earlier releases. The lanes of
    // scripts/ci/lib/rails-private-state.js run each artifact in Rails.
    name: "rails_private_state",
    sourceRoot: "test/fixtures/rails_private_state/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/channels/application_cable/connection.rb",
      "app/channels/tally_channel.rb",
      "app/controllers/tally_controller.rb",
      "app/jobs/tally_job.rb",
      "app/mailers/tally_mailer.rb",
    ],
  },
  {
    // The same fixture under the opt-in -D reflaxe_ruby_private_members: the
    // job and the connection declare the accessors of their private variables
    // below `private` too (the other artifacts do not change).
    name: "rails_private_state_private_members",
    sourceRoot: "test/fixtures/rails_private_state/src_haxe",
    defines: ["reflaxe_ruby_rails", "reflaxe_ruby_private_members"],
    files: ["app/channels/application_cable/connection.rb", "app/jobs/tally_job.rb"],
  },
  {
    // The typed mailer lifecycle (haxe_ruby-5ef1.49) beyond the canonical
    // example: every MailDefaults header and its Rails name, list values, a
    // constant, afterAction with except, and a callback named with @:native.
    // AlertMailer has the delivery callbacks, rescueFrom, computed defaults,
    // and mailViews (haxe_ruby-5ef1.50).
    // test:action-mailer owns the declarations that must not compile.
    name: "rails_mailer_lifecycle",
    sourceRoot: "test/fixtures/rails_mailer_lifecycle/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/mailers/alert_mailer.rb", "app/mailers/digest_mailer.rb", "test/generated/mailers/alert_mailer_haxe_test.rb"],
  },
  {
    // Models that send a Turbo page refresh after a commit, and a page that
    // listens to the same streams. test:turbo-streams runs both in Rails.
    name: "rails_model_broadcasts",
    sourceRoot: "test/fixtures/rails_model_broadcasts/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: ["app/models/card.rb", "app/models/comment.rb", "app/models/notice.rb", "app/views/boards/show.html.erb"],
  },
  {
    // The test helpers in Minitest and in RSpec, from one set of checks.
    // test:rails-test-helpers runs both files in Rails.
    name: "rails_test_helpers",
    sourceRoot: "test/fixtures/rails_test_helpers/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/controllers/boards_controller.rb",
      "app/models/board.rb",
      "app/views/boards/edit.html.erb",
      "db/migrate/20261224000001_create_boards.rb",
      "test/generated/helpers_haxe_test.rb",
      "spec/generated/helpers_haxe_spec.rb",
    ],
  },
  {
    name: "todoapp_rails",
    // Same defines as `scripts/rails/todoapp.js compile`, so the snapshot is the app the gates run.
    // One more define: the migrations hold a duplicate foreign key (CreateTodos, UpdateTodos) and its
    // repair (DeduplicateTodosUserForeignKey). The strict define proves that the repair ends the report.
    defines: ["reflaxe_ruby_rails", "railshx_strict_required_filters", "reflaxe_ruby_strict_types", "reflaxe_ruby_strict_duplicate_foreign_keys"],
	    sourceRoot: "examples/todoapp_rails/src",
	    entry: todoappSourcesArgs(join(root, "examples", "todoapp_rails", "src")),
	    files: [
	      "app/lib/railshx/generated/shared/todo_rules.rb",
	      "app/models/todo.rb",
	      "app/models/user.rb",
	      "app/models/chat_message.rb",
	      "app/controllers/application_controller.rb",
	      "app/controllers/todos_controller.rb",
	      "app/controllers/users_controller.rb",
	      "app/controllers/sessions_controller.rb",
	      "app/controllers/chat_messages_controller.rb",
	      "app/jobs/send_welcome_email_job.rb",
	      "app/mailers/user_mailer.rb",
	      "app/views/user_mailer/welcome.html.erb",
	      "app/views/user_mailer/welcome.text.erb",
	      "app/views/todos/index.html.erb",
	      "app/views/todos/_app_top_bar.html.erb",
	      "app/views/todos/_card.html.erb",
	      "app/views/todos/_chat_message.html.erb",
	      "app/views/todos/_chat_panel.html.erb",
	      "app/views/todos/_dashboard.html.erb",
	      "app/views/todos/_list.html.erb",
	      "app/views/todos/_summary.html.erb",
	      "app/views/todos/_typed_form.html.erb",
	      "app/views/devise/sessions/new.html.erb",
	      "app/views/users/_errors.html.erb",
	      "app/views/users/index.html.erb",
	      "app/views/layouts/application.html.erb",
	      "db/migrate/20260101000000_create_todos.rb",
	      "db/migrate/20260101000001_update_todos.rb",
	      "db/migrate/20260101000002_update_users.rb",
	      "db/migrate/20260101000003_create_chat_messages.rb",
	      "db/migrate/20260101000004_add_devise_to_users.rb",
	      "db/migrate/20260101000005_deduplicate_todos_user_foreign_key.rb",
	      "test/generated/models/todo_haxe_test.rb",
	      "test/generated/models/user_haxe_test.rb",
	      "test/generated/controllers/todos_haxe_request_test.rb",
	      "test/generated/controllers/users_haxe_request_test.rb",
	      "test/generated/mailers/welcome_mail_haxe_test.rb",
	      "test/mailers/previews/user_mailer_preview.rb",
	      "config/routes.rb",
	      ".railshx/routes.haxe.json",
	      ".railshx/manifest.json",
	      "_GeneratedFiles.json",
	    ],
	  },
  {
    // Haxe std types in Rails output. The snapshot is the emitted file set and
    // load order; test:rails-std-support runs it in Ruby and under Rails.
    name: "rails_std_support",
    sourceRoot: "test/rails_std_support/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    includePackages: ["views"],
    files: [
      "app/lib/railshx/generated/services/inventory_report.rb",
      "app/lib/railshx/generated/services/stock_units.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/ds/list.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/ds/list/list_iterator.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/ds/list/list_node.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/ds/option.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/ds/string_map.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/i_map.rb",
      "app/lib/railshx/runtime/haxe_std/haxe/json.rb",
      "app/lib/railshx/runtime/haxe_std/hx_date.rb",
      "app/lib/railshx/runtime/haxe_std/hx_math.rb",
      "app/lib/railshx/runtime/haxe_std/int.rb",
      "app/lib/railshx/runtime/haxe_std/lambda.rb",
      "app/lib/railshx/runtime/haxe_std/ruby/native_hash.rb",
      "app/lib/railshx/runtime/haxe_std/ruby/native_hash_entry.rb",
      "app/lib/railshx/runtime/haxe_std/ruby/native_iterator.rb",
      "app/lib/railshx/runtime/haxe_std/sys/file_system.rb",
      "app/lib/railshx/runtime/haxe_std/sys/io/file.rb",
      "app/lib/railshx/runtime/haxe_std/unicode_string/unicode_string_impl.rb",
      "app/views/inventory/_names.html.erb",
      "app/views/inventory/_summary.html.erb",
      "config/initializers/railshx_haxe_std.rb",
      "run.rb",
    ],
  },
  {
    // Hostile string literals in every RailsHx artifact kind. The snapshots are
    // the escaping contract; test:rails-literal-escaping proves it in Ruby.
    name: "rails_literal_escaping",
    sourceRoot: "test/rails_literal_escaping/src_haxe",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "app/models/hostile_account.rb",
      "app/views/hostile/_allowed_sinks.html.erb",
      "app/views/hostile/_expressions.html.erb",
      "app/views/hostile/_hand_built.html.erb",
      "app/views/hostile/_literals.html.erb",
      "config/routes.rb",
      "db/migrate/20260201000000_create_hostile_notes.rb",
      "test/generated/models/hostile_literal_haxe_test.rb",
    ],
  },
  {
    name: "rails_test_adapters",
    defines: ["reflaxe_ruby_rails"],
    files: [
      "test/generated/models/adapter_model_haxe_test.rb",
      "spec/generated/models/adapter_model_haxe_spec.rb",
      "spec/generated/controllers/adapter_request_haxe_spec.rb",
    ],
  },
];

const routeGeneratorCases = [
  {
    name: "routes_generator",
    input: "test/fixtures/rails_routes/routes.txt",
    output: "src_haxe/routes/Routes.hx",
    files: ["src_haxe/routes/Routes.hx"],
    className: "Routes",
  },
  {
    name: "routes_generator_complex",
    input: "test/fixtures/rails_routes/complex_routes.txt",
    output: "src_haxe/routes/ComplexRoutes.hx",
    files: ["src_haxe/routes/ComplexRoutes.hx"],
    className: "ComplexRoutes",
  },
  {
    name: "routes_generator_devise",
    input: "test/fixtures/rails_routes/devise_routes.txt",
    output: "src_haxe/routes/DeviseRoutes.hx",
    files: ["src_haxe/routes/DeviseRoutes.hx"],
    className: "DeviseRoutes",
  },
];

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  console.error("Unable to find vendored Reflaxe source for snapshots.");
  process.exit(1);
}

// Cases are independent: each one writes only below its own two output directories. A small pool
// therefore cuts wall time without changing what a case checks. The two compiles of one case still
// run one after the other, so the determinism check compares two complete, separate compiler runs.
const defaultWorkers = 3;
const workersEnv = "SNAPSHOT_WORKERS";

// A failed check inside one case. It carries the text to print, so the pool can finish the other
// cases and then report every failure in declaration order, whichever worker found it first.
class SnapshotFailure extends Error {}

const tasks = [
  ...cases.map((testCase) => ({ testCase, produce: compileCase })),
  ...routeGeneratorCases.map((testCase) => ({ testCase, produce: runRouteGeneratorCase })),
];

const snapshotRoot = join(root, "test", "snapshots", "m1");

// Snapshot directories that another gate compares. This harness does not read
// them; it names the owner so that a directory without any owner fails.
const externalSnapshotOwners = {
  rails_adopt_devise: "scripts/ci/rails-adopt-generator-smoke.js",
  rails_adopt_gem: "scripts/ci/rails-adopt-generator-smoke.js",
  rails_adopt_rbs: "scripts/ci/rails-adopt-generator-smoke.js",
  rbs_generator: "scripts/ci/rbs-generator-smoke.js",
};

main().catch((error) => {
  console.error(error);
  process.exit(1);
});

async function main() {
  const workers = Math.min(workerCount(), tasks.length);
  const startedAt = Date.now();
  // Haxe creates each case's output directory and any missing parents. Two
  // workers that start at once can both try to create the shared parent, and
  // one compile then fails with "File exists". Create the shared parents first.
  for (const dir of ["snapshots", "snapshots_stability"]) {
    mkdirSync(join(root, "test", ".generated", dir), { recursive: true });
  }
  // One slot per case, in declaration order. Completion order never reaches the output.
  const failures = new Array(tasks.length).fill(null);
  let nextIndex = 0;

  async function worker() {
    while (nextIndex < tasks.length) {
      const index = nextIndex;
      nextIndex += 1;
      try {
        await runCase(tasks[index]);
      } catch (error) {
        if (!(error instanceof SnapshotFailure)) {
          throw error;
        }
        failures[index] = error;
      }
    }
  }

  await Promise.all(Array.from({ length: workers }, () => worker()));

  const failed = failures.filter((failure) => failure != null);
  for (const failure of failed) {
    console.error(failure.message);
  }
  const unlisted = unlistedSnapshotFiles();
  if (unlisted.length > 0) {
    console.error(
      `[snapshots] ${unlisted.length} committed snapshot path(s) have no owner, so no gate compares them:\n`
        + unlisted.map((line) => `  ${line}`).join("\n")
        + "\nAdd the file to its case in scripts/ci/snapshot-harness.js, or delete it.",
    );
    process.exit(1);
  }
  const seconds = Math.round((Date.now() - startedAt) / 1000);
  if (failed.length > 0) {
    console.error(`[snapshots] ${failed.length} of ${tasks.length} cases failed (${workers} workers, ${seconds}s)`);
    process.exit(1);
  }
  console.log(`[snapshots] OK (${tasks.length} cases, ${workers} workers, ${seconds}s)`);
}

// A committed file that no case lists is never compared, so it can go stale
// without a failure (for example a file the compiler stopped writing). Every
// file below test/snapshots/m1 must be in the `files` of the case that owns
// its directory, and every directory must be a case or have a named owner.
function unlistedSnapshotFiles() {
  const listed = new Map(tasks.map(({ testCase }) => [testCase.name, new Set(testCase.files)]));
  const problems = [];
  for (const entry of readdirSync(snapshotRoot, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) {
    const label = `test/snapshots/m1/${entry.name}`;
    if (!entry.isDirectory()) {
      problems.push(`${label} (a file outside any case directory)`);
    } else if (listed.has(entry.name)) {
      const files = listed.get(entry.name);
      for (const file of walkFiles(join(snapshotRoot, entry.name))) {
        if (!files.has(file)) problems.push(`${label}/${file}`);
      }
    } else if (!(entry.name in externalSnapshotOwners)) {
      problems.push(`${label}/ (no case and no entry in externalSnapshotOwners)`);
    }
  }
  for (const [name, owner] of Object.entries(externalSnapshotOwners)) {
    if (listed.has(name)) problems.push(`externalSnapshotOwners.${name} is also a harness case`);
    else if (!existsSync(join(snapshotRoot, name))) problems.push(`externalSnapshotOwners.${name} has no directory`);
    else if (!existsSync(join(root, owner))) problems.push(`externalSnapshotOwners.${name} names ${owner}, which does not exist`);
  }
  return problems;
}

// Paths below `dir`, relative to it, with `/` separators and in sorted order.
function walkFiles(dir) {
  const files = [];
  const walk = (current) => {
    for (const entry of readdirSync(current, { withFileTypes: true })) {
      const path = join(current, entry.name);
      if (entry.isDirectory()) walk(path);
      else files.push(relative(dir, path).split(sep).join("/"));
    }
  };
  walk(dir);
  return files.sort();
}

function workerCount() {
  const raw = process.env[workersEnv];
  if (raw == null || raw === "") {
    return defaultWorkers;
  }
  if (!/^[1-9]\d*$/.test(raw)) {
    console.error(`[snapshots] ${workersEnv} must be a positive integer; got ${JSON.stringify(raw)}.`);
    process.exit(1);
  }
  return Number(raw);
}

async function runCase({ testCase, produce }) {
  const outputDir = join(root, "test", ".generated", "snapshots", testCase.name);
  const stabilityOutputDir = join(root, "test", ".generated", "snapshots_stability", testCase.name);
  rmSync(outputDir, { force: true, recursive: true });
  rmSync(stabilityOutputDir, { force: true, recursive: true });
  await produce(testCase, outputDir);

  const unreachable = unreachableRuntimeUses(outputDir);
  if (unreachable.length > 0) {
    throw new SnapshotFailure(`[snapshots] ${testCase.name}: a generated Rails file uses the hxruby runtime, and nothing loads it first:\n  ${unreachable.join("\n  ")}`);
  }
  for (const relativeFile of testCase.files) {
    compareSnapshot(testCase.name, relativeFile, outputDir);
  }

  if (!update) {
    await produce(testCase, stabilityOutputDir);
    for (const relativeFile of testCase.files) {
      compareStableOutput(testCase.name, relativeFile, outputDir, stabilityOutputDir);
    }
  }
}

function compileCase(testCase, outputDir) {
  const args = [
    "-D",
    `ruby_output=${outputDir}`,
    "-D",
    "reflaxe_runtime",
  ];
  if (testCase.strictExamples !== false) {
    args.push("-D", "reflaxe_ruby_strict_examples");
  }
  for (const define of testCase.defines ?? []) {
    args.push("-D", define);
  }
  for (const extraClassPath of testCase.extraClassPaths ?? []) {
    args.push("-cp", join(root, extraClassPath));
  }
  args.push(
    "-cp",
    join(root, "src"),
    "-cp",
    join(root, testCase.sourceRoot ?? join("examples", testCase.name)),
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
  );
  for (const includePackage of testCase.includePackages ?? []) {
    args.push("--macro", `include("${includePackage}")`);
  }
  if (testCase.dceFull) {
    args.push("--macro", 'haxe.macro.Compiler.keep("Main")', "--dce", "full");
  }
  args.push(...(testCase.entry ?? ["-main", "Main"]));
  return run(testCase.name, "haxe", args);
}

async function run(caseName, command, args) {
  const result = await spawnBounded(command, args, { cwd: root });
  if (result.status !== 0) {
    throw new SnapshotFailure(
      `${result.stdout}${result.stderr}Snapshot case ${caseName} failed: ${command} exited with ${result.status ?? result.signal ?? "no status"}`,
    );
  }
  return result;
}

function runRouteGeneratorCase(testCase, outputDir) {
  return run(testCase.name, "ruby", [
    "-I",
    join(root, "lib"),
    join(root, "scripts", "rails", "generate-routes.rb"),
    "--input",
    join(root, testCase.input),
    "--output",
    join(outputDir, testCase.output),
    "--class",
    testCase.className,
    "--root",
    outputDir,
  ]);
}

function compareSnapshot(caseName, relativeFile, outputDir) {
  const actualPath = join(outputDir, relativeFile);
  const snapshotPath = join(root, "test", "snapshots", "m1", caseName, relativeFile);
  if (!existsSync(actualPath)) {
    throw new SnapshotFailure(`Missing generated snapshot file: ${actualPath}`);
  }

  const actual = readFileSync(actualPath, "utf8");
  assertStableText(`${caseName}/${relativeFile}`, actual);
  if (update) {
    mkdirSync(dirname(snapshotPath), { recursive: true });
    writeFileSync(snapshotPath, actual);
    return;
  }

  if (!existsSync(snapshotPath)) {
    throw new SnapshotFailure(
      `Missing snapshot: ${snapshotPath}\nRun UPDATE_SNAPSHOTS=1 npm run test:snapshots to create it.`,
    );
  }

  const expected = readFileSync(snapshotPath, "utf8");
  if (actual !== expected) {
    throw new SnapshotFailure(
      `Snapshot mismatch: ${caseName}/${relativeFile}\nRun UPDATE_SNAPSHOTS=1 npm run test:snapshots if this change is intentional.`,
    );
  }
}

function compareStableOutput(caseName, relativeFile, firstOutputDir, secondOutputDir) {
  const firstPath = join(firstOutputDir, relativeFile);
  const secondPath = join(secondOutputDir, relativeFile);
  if (!existsSync(secondPath)) {
    throw new SnapshotFailure(`Missing second-pass generated snapshot file: ${secondPath}`);
  }

  const first = readFileSync(firstPath, "utf8");
  const second = readFileSync(secondPath, "utf8");
  assertStableText(`${caseName}/${relativeFile} second pass`, second);
  if (first !== second) {
    throw new SnapshotFailure(`Non-deterministic snapshot output: ${caseName}/${relativeFile}`);
  }
}

function assertStableText(label, content) {
  if (content.includes("\r")) {
    throw new SnapshotFailure(`Snapshot contains CRLF/CR line endings: ${label}`);
  }
  if (!content.endsWith("\n")) {
    throw new SnapshotFailure(`Snapshot is missing trailing newline: ${label}`);
  }
  if (content.includes(root)) {
    throw new SnapshotFailure(`Snapshot contains workspace-local absolute path: ${label}`);
  }
  const globalLookingTemp = content.match(/__hx\d{4,}/);
  if (globalLookingTemp) {
    throw new SnapshotFailure(
      `Snapshot contains global-looking Haxe temp suffix ${globalLookingTemp[0]}: ${label}\n`
        + "Temp locals should use deterministic per-scope suffixes like __hx0.",
    );
  }
}

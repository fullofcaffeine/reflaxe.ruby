# Examples

Each directory here is a small Haxe program that the compiler turns into Ruby.
`npm run test:examples-compile` compiles all of them, and
[`test/example-contracts.json`](../test/example-contracts.json) names the test
that owns each one.

The examples are in three groups:

- [Language tour](#language-tour): read these first. Each one shows a Haxe
  feature and a compile error you can cause with a one-line edit.
- [Compiler fixtures](#compiler-fixtures): these pin compiler output. They are
  not written as teaching material.
- [Rails examples](#rails-examples) and
  [Ruby interop examples](#ruby-interop-examples): one feature each, with the
  mistake that the type checker catches.

## Compile One Example

Run this from the repository root. Replace `hello_world` with the example name.

```bash
haxe -D ruby_output=out/hello_world -D reflaxe_runtime \
  -cp src -cp examples/hello_world -cp vendor/reflaxe/src \
  --macro "reflaxe.ruby.CompilerBootstrap.Start()" \
  --macro "reflaxe.ruby.CompilerInit.Start()" -main Main
ruby out/hello_world/run.rb
```

- Rails examples also need `-D reflaxe_ruby_rails`. Their output is a set of
  Rails files (`app/models`, `app/views`, and so on), not a program to run.
- `ruby_interop` and `ruby_extensions` call plain Ruby files that are kept in
  their `support/` directory. The generated program loads them with
  `require_relative`, so copy the directory next to the output before you run
  it, for example `cp -R examples/ruby_interop/support out/ruby_interop/`.
  Their `npm run test:*` command does the same.

To compare with the Haxe interpreter, run `haxe -main Main --interp` inside the
example directory. An example that imports `ruby.*` (`hello_world`,
`exception_flow`) also needs `-cp ../../std`. Examples that depend on Ruby
behavior (`exception_flow`, the interop examples and the Rails examples) have
no interpreter result to compare with.

## Try A Compile Error

Most examples have a `Try it:` comment. It names one edit and the compile
error that the edit causes. Each error text was copied from a real compile.
Make the edit, run the compile command, and read the error.

Some examples also keep committed negative fixtures in a `negative/`
directory (`ruby_interop`, `rails_interop_app`, `shared_domain`). Each file
makes one mistake that plain Ruby or Rails finds only when the code runs, or
never, and names the compile error in an `Expected compile error:` line. The
example's test compiles every file and fails unless the compile fails with
that error at that file.

## Language Tour

| Example | What it shows | Try it |
|---|---|---|
| [`hello_world`](hello_world/Main.hx) | The smallest program. | Misspell `puts` as `putz`: `Unknown identifier : putz`<!-- error: puts-typo -->. |
| [`enum_adt`](enum_adt/Main.hx) | Enums whose constructors carry typed values, read through a `switch` with no catch-all case. | `Some("41")`: `String should be Int`<!-- error: enum-payload-type -->. Delete `case None:`: `Unmatched patterns: None`<!-- error: switch-none -->. |
| [`switch_cases`](switch_cases/Main.hx) | A `switch` must handle every enum constructor. | Delete `case Blue:`: `Unmatched patterns: Blue`<!-- error: switch-blue -->. |
| [`lambda_values`](lambda_values/Main.hx) | Function values whose types the compiler infers. | `addOne("2")`: `String should be Int`<!-- error: lambda-argument -->. |
| [`null_safety`](null_safety/Main.hx) | `@:nullSafety(Strict)`: a value that can be null must be checked before use. | Add `Sys.println(name.length);`: `Null safety: Cannot access "length" of a nullable value.`<!-- error: null-access --> |
| [`exception_flow`](exception_flow/Main.hx) | A typed error class, `FlowError`, with its own field. | `error.kode`: `FlowError has no field kode (Suggestion: code)`<!-- error: error-field-typo -->. |

Each tour test (`npm run test:hello-world`, `test:enum-adt`,
`test:switch-cases`, `test:lambda-values`, `test:null-safety`,
`test:exception-flow`) runs the example under both profiles, `ruby_first` and
`portable`. All except `exception_flow` are also run on the Haxe interpreter,
and the three results must be the same text.

## Compiler Fixtures

| Example | What it pins |
|---|---|
| [`core_subset`](core_subset/Main.hx) | Arithmetic, `if`, `while`, array and object literals, printing. |
| [`class_members`](class_members/Main.hx) | Static state, static initializers, rebindable `dynamic` methods. |
| [`stdlib_mvp`](stdlib_mvp/Main.hx) | The supported part of the Haxe standard library. |
| [`rails_autoload`](rails_autoload/Main.hx) | Rails output paths and constant names that Zeitwerk can load. |
| [`engine_plugin`](engine_plugin/Main.hx) | Output under an engine-local root (`reflaxe_ruby_rails_output_root`). |

The regression cases for catch order, native Ruby errors and rethrow are not
an example. They are in
[`test/fixtures/exception_flow_regressions`](../test/fixtures/exception_flow_regressions/src_haxe/Main.hx),
and `npm run test:exception-flow` runs them. The order and de-duplication of
`require` lines from `@:rubyRequire` (formerly `examples/require_metadata`) is
the fixture
[`test/fixtures/require_registry`](../test/fixtures/require_registry/Main.hx),
and `npm run test:require-registry` runs it.

## Rails Examples

The canonical application is [`todoapp_rails`](todoapp_rails/README.md). Start
there for a full app with a developer loop, Rails tests and browser tests.

Each example below shows one Rails feature. The "Rails behavior" column says
what happens in a plain Rails app, where the same mistake is found only when
the code runs. `npm run test:plain-rails-claims` checks that column with the
verified Rails version, except these claims: a misspelled column in a permit
list, and what a browser does with a bad payload, with a wrong Turbo target id,
and with a badge or a card that has no style.

| Example | What it shows | Mistake caught at compile time | Rails behavior without the check |
|---|---|---|---|
| [`active_record_model`](active_record_model/README.md) | Typed queries, scopes and associations. | An unknown column, or a value of the wrong type, in `where`. | An unknown column raises when the query runs. Rails casts a wrong-typed value without an error. |
| [`action_controller_params`](action_controller_params/README.md) | A controller: filters, strong params, responses. | A `beforeAction` that names a method that does not exist. A misspelled column in the permit list. | `NoMethodError` on the first request. Rails drops the value of the misspelled column. |
| [`rails_routes_dsl`](rails_routes_dsl/README.md) | Routes written in Haxe. | A route to an action that the controller does not have. | `ActionNotFound` when the route is requested. |
| [`action_mailer`](action_mailer/README.md) | A mailer with HHX templates. | A local that the mail template needs is missing. | The error is raised when the mail renders, often in a job. |
| [`active_job`](active_job/README.md) | Jobs with typed `performLater`. | `performLater("42", ...)` when `perform` takes an `Int`. | The job is enqueued. Any failure comes later, in the worker. |
| [`action_cable`](action_cable/README.md) | A channel with a typed broadcast payload. | A payload field of the wrong type. | The browser receives the bad payload. Nothing fails on the server. |
| [`action_cable_browser`](action_cable_browser/README.md) | The browser side of a channel, and a browser test written in Haxe. | A param, an action, or a payload field that the channel does not have. | The browser shows `undefined`, or the subscription gets no message. |
| [`turbo_streams`](turbo_streams/README.md) | Turbo Stream renders and broadcasts. | A missing partial local. A target id repeated as a loose String. | The partial raises when it renders. A misspelled target id matches no element, and nothing reports it. |
| [`components`](components/README.md) | A partial used as a component with a slot. | A missing component local. A misspelled card style. | The missing local raises when the partial renders. Nothing reports the style. |
| [`active_storage`](active_storage/Main.hx) | Attachment refs generated from the model. | A misspelled attachment name. | `NoMethodError` when the line runs. |
| [`active_support_facades`](active_support_facades/Main.hx) | ActiveSupport receiver methods through `using`. | `squish()` on a value that is not a String. | `NoMethodError` when the line runs. |
| [`instrumentation`](instrumentation/Main.hx) | `ActiveSupport::Notifications` with a typed payload. | A payload field of the wrong type. | A subscriber reads a wrong or missing value. |
| [`rails_test_adapters`](rails_test_adapters/Main.hx) | Tests written in Haxe, emitted as Minitest and RSpec files. | None shown. `REQUIRE_RAILS=1 npm run test:scaffold-cli` runs the output in small Rails apps: the Minitest file with `bin/rails test`, the specs with `bundle exec rspec`. | |
| [`rails_interop_app`](rails_interop_app/README.md) | Haxe added to an existing Rails app with ERB and Ruby services. | A wrong local for an existing ERB partial, a missing ERB file, a misspelled badge tone, a price passed as a String to a Ruby service that takes Integer cents (`negative/`). | A missing local or file raises when the page renders. The tone typo renders an unstyled badge, and the String price shows "$0.13", with no error. |

## Ruby Interop Examples

These do not use Rails.

| Example | What it shows | Mistake caught at compile time |
|---|---|---|
| [`ruby_interop`](ruby_interop/Main.hx) | A std facade (`ruby.Json`), an extern for a Ruby library (`Shellwords`), and an extern for app-owned Ruby with keywords, optional keywords, blocks, symbols and method values. | A misspelled keyword: `Object requires field name`<!-- error: extern-keyword-typo -->. A misspelled Ruby method: `Class<ShellWords> has no field splitt (Suggestion: split)`<!-- error: extern-method-typo --> (`negative/`). |
| [`ruby_callable_abi`](ruby_callable_abi/README.md) | Haxe functions that become Ruby `yield` and `&block`. | A block that returns the wrong type: `String should be Int`<!-- error: block-result-type -->. |
| [`ruby_extensions`](ruby_extensions/README.md) | `include`, `extend` and monkey patches as typed contracts. | A misspelled mixed-in method: `LegacyPost has no field slugg (Suggestion: slug)`<!-- error: mixin-method-typo -->. |
| [`rubyhx_cli`](rubyhx_cli/README.md) | A library and a command-line tool with no Rails. | A wrong argument to the library API. |
| [`shared_domain`](shared_domain/README.md) | One validation contract compiled to Ruby and JavaScript. | A `switch` that omits an error constructor: `Unmatched patterns: PriorityOutOfRange`<!-- error: shared-error-case -->, on both targets (`negative/`). |

## Limits To Know

- A small program still emits the `hxruby` runtime and Haxe standard-library
  files. `hello_world` is one `puts` and emits about 50 Ruby files.
- Printing a value that can be null, or that is not a `String`, goes through
  `HXRuby.stringify` to give the Haxe text (`null`, `1.5`, `[1,2]`). A
  `String` that the compiler proves to hold a value prints as it is:
  `puts("...")`.

# RailsHx Gradual Adoption

RailsHx should make mixed Rails apps boring. A team can start with a quick pure Rails/Ruby/ERB PoC, wrap the stable seams in typed Haxe, and later convert pieces to Haxe/HHX without breaking normal Rails callers.

## Boundary Model

RailsHx-authored UI is HHX-first. Existing Rails UI is external Rails source.

- Use HHX and `@:railsTemplateAst(...)` for new Haxe-owned templates, partials, and layouts.
- Use `Template.existing("path") : Template<TLocals>` when Haxe renders an existing ERB partial/template that is discoverable under `app/views` or `rails/app/views`. The macro looks in the project only: from the source file's directory up to the compiler working directory, in the working directory itself (the Rails root when you compile with `bundle exec rake hxruby:compile`), and in the `ruby_output` Rails app. A file found only in a parent directory above the working directory is warning `RHX2015`; `-D reflaxe_ruby_strict_view_roots` makes it an error. The compile server types the referencing module again when the ERB file changes or is deleted.
- Reserve lower-level `Template.external("path") : Template<TLocals>` for unusual/test layouts where the macro cannot discover the file, and document why the filesystem check cannot apply.
- Missing `Template.existing(...)` / `Component.existing(...)` files fail during Haxe compilation; use this as the default for gradual conversion from Rails-owned ERB to typed HHX.
- Use `@:native("RubyConstant") extern class ...` for existing Ruby services, helpers, components, and framework objects.
- Let Ruby consume generated Haxe through normal Rails constants and normal `render partial:` calls.

This keeps the Haxe side typed while preserving the core Rails promise: generated Ruby and generated views look like ordinary Rails artifacts.

## Haxe Consumes Existing ERB

Define the locals contract in Haxe:

```haxe
typedef LegacyBadgeLocals = {
	var label:String;
	var tone:String;
}
```

Render the existing partial from HHX:

```haxe
<partial template=${(Template.existing("legacy/badge") : Template<LegacyBadgeLocals>)} locals=${{
	label: locals.legacyBadgeLabel,
	tone: "warm"
}} />
```

RailsHx emits a normal Rails render call and does not emit or overwrite `app/views/legacy/_badge.html.erb`.

To scaffold this boundary in an existing app, use the Ruby-native adoption generator:

```bash
bin/rails generate hxruby:adopt --template legacy/badge --locals label:String,tone:String
rake rails:adopt ARGS="--template legacy/badge --locals label:String,tone:String"
```

Inside a Rails app with the gem tasks loaded, the equivalent host-framework command is:

```bash
bundle exec rake hxruby:gen:adopt TEMPLATE=legacy/badge LOCALS=label:String,tone:String
```

The generated Haxe wrapper owns only the typed `Template.existing(...)`/`Template.external(...)` contract. The existing ERB file remains Rails-owned source.

## Haxe Consumes Existing Ruby

Wrap Ruby with a typed extern:

```haxe
@:native("LegacyPriceFormatter")
extern class LegacyPriceFormatter {
	public static function call(cents:Int):String;

	@:native("badge_label")
	public static function badgeLabel(kind:String, cents:Int):String;
}
```

The generated Ruby remains direct and recognizable:

```ruby
LegacyPriceFormatter.badge_label("poc", 1299)
```

Prefer externs and typed facades over raw `__ruby__` so app code remains searchable, type-checkable, and portable where it matters.

The adoption generator can also scaffold the extern shell:

```bash
bin/rails generate hxruby:adopt --service LegacyPriceFormatter
rake rails:adopt ARGS="--service LegacyPriceFormatter"
```

For an explicit Ruby source file, it can also infer starter signatures:

```bash
bin/rails generate hxruby:adopt \
  --service LegacyPriceFormatter \
  --service-source app/services/legacy_price_formatter.rb

rake rails:adopt ARGS="--service LegacyPriceFormatter --service-source app/services/legacy_price_formatter.rb"
```

The service source path is checked to stay inside the app/output root and parsed with `Ripper`; app code is not executed. The generator emits constructors from `initialize`, instance methods from `def method`, and static methods from `def self.method`. Required arguments default to `Dynamic`; optional arguments with obvious scalar defaults become `String`, `Int`, `Float`, or `Bool`. Ambiguous splats, keyword-heavy signatures, and blocks are marked as TODO comments instead of guessed unsafely.

If a service already has RBS, prefer that as the deterministic type source:

```bash
bin/rails generate hxruby:adopt \
  --service RbsPriceFormatter \
  --rbs sig/rbs_price_formatter.rbs

rake rails:adopt ARGS="--service RbsPriceFormatter --rbs sig/rbs_price_formatter.rbs"

bundle exec rake hxruby:gen:adopt \
  SERVICE=RbsPriceFormatter \
  RBS=sig/rbs_price_formatter.rbs
```

RBS-backed adoption is file-backed and fail-closed. A missing `--rbs` path is a
generator error, and the canonical file must stay inside the canonical
app/output root; an app-local symlink cannot escape that boundary. The strict
deterministic subset supports fully qualified class/module declarations,
`initialize`, instance methods, and `self.method` signatures with one simple
required/optional positional signature. `String`, `Integer`/`int`,
`Float`/`float`, `bool`/`boolish`/`Boolean`, `Symbol`, recursive `Array<T>`, and
nilable `T?` forms lower precisely to Haxe types. Constructor returns must be
`void`.

RBS is a precise-or-omitted contract: open top types, `Object`, domain types,
keyword/splat/block shapes, overloads, unsupported containers, malformed
signatures, and unsupported returns omit the entire method with an actionable
review comment. They never introduce `Dynamic`, `cast`, `untyped`, or raw Ruby
into the generated extern. Structurally malformed files fail the generator
instead of producing a partial contract. LLM-generated suggestions may help
draft omitted signatures later, but they remain advisory patches and cannot
bypass generator validation, Haxe compilation, Ruby syntax checks, or Rails
runtime gates.

If the Ruby source carries YARD documentation but no RBS, adopt its typed
service contract directly:

```bash
bin/rails generate hxruby:adopt \
  --service Billing::PriceFormatter \
  --yard app/services/billing/price_formatter.rb

rake rails:adopt ARGS="--service Billing::PriceFormatter --yard app/services/billing/price_formatter.rb"

bundle exec rake hxruby:gen:adopt \
  SERVICE=Billing::PriceFormatter \
  YARD=app/services/billing/price_formatter.rb
```

The YARD lane reads the checked Ruby file with `Ripper`; it never loads or
executes application code. The requested constant must be explicit, the path
must stay inside the app/output root, and missing, unsafe, or unparseable input
fails the generator. Nested module/class constants, `initialize`, instance
methods, and `self.method` are supported when they use required or optional
positional arguments. Tags must be in the contiguous comment block immediately
above the method and may use either conventional parameter layout:

```ruby
# @param currency [String] ISO currency code
# @param [Integer, nil] cents optional amount
# @return [String] rendered label
def label_for(currency, cents = nil)
end
```

The first type subset maps `String`, `Integer`/`Fixnum`, `Float`,
`Boolean`/`bool`, `TrueClass`/`FalseClass`, and `Symbol` to their precise Haxe
equivalents. It also supports recursive `Array<T>`, a top-level `nil` union as
`Null<T>`, `[true, false]` as `Bool`, and `void` for returns. Broad types such as
`Numeric`, free-form domain types, other unions/containers, malformed or
mismatched tags, overload/option/yield tags, keyword/splat/block/post arguments,
and missing returns are not guessed. The whole method is omitted from the extern
with an actionable review comment, so the YARD lane never introduces
`Dynamic`, `cast`, `untyped`, or raw Ruby into the generated contract.

When multiple metadata sources describe the same service, deterministic
precedence is RBS, then YARD, then loose Ruby `--service-source` inference. This
lets a formal RBS contract override documentation while still preferring typed
YARD evidence over shape-only Ruby inference. LLM suggestions remain advisory
patches after this deterministic pass and must still compile and pass runtime
gates.

For an installed generic gem, RailsHx performs that YARD selection
automatically inside the Bundler-owned boundary:

```bash
bin/rails generate hxruby:adopt --gem some_gem --discover
bin/rails generate hxruby:adopt --gem some_gem --write contracts

bundle exec rake hxruby:gen:adopt GEM=some_gem WRITE=contracts
```

The generator resolves the gem from the app `Gemfile`/Bundler definition,
canonicalizes its `lib` root, rejects Ruby-source symlinks that escape that
root, and parses source without requiring it. Discovery reports constants that
have real YARD signature tags. During writes, those constants become strict
YARD contracts: supported methods are precise, while undocumented, unsupported,
complex, or source-only reopened methods are emitted only as review comments.
The generated YARD-backed extern therefore contains no `Dynamic`, `cast`,
`untyped`, or raw Ruby fallback. A constant with no YARD signature metadata
keeps the older explicit Ruby-shape review skeleton so adoption does not pretend
that source alone proved application types.

Add or tighten method signatures as the Ruby boundary stabilizes, then let Haxe enforce those calls from app code.

For Ruby extension modules, the generator can inspect a checked source file and scaffold `@:rubyMixin` contracts:

```bash
bin/rails generate hxruby:adopt \
  --extension-source app/models/concerns/sluggable.rb \
  --extension-module Sluggable

rake rails:adopt ARGS="--extension-source app/models/concerns/sluggable.rb --extension-module Sluggable"

bundle exec rake hxruby:gen:adopt \
  EXTENSION_SOURCE=app/models/concerns/sluggable.rb \
  EXTENSION_MODULE=Sluggable
```

This reads Ruby source through `Ripper`; it does not execute app code. Source paths must stay inside the app/output root. It emits instance and class-method contracts such as `SluggableInstance` and `SluggableClassMethods`, using `Dynamic` placeholders plus review comments when Ruby source has no type metadata. Simple required/optional arguments are emitted; splats, keyword-heavy signatures, and blocks are skipped with a comment so the generated Haxe remains compileable. Missing source files fail closed.

Generator inputs that become Haxe source are validated before files are written:
`--package` must be a safe Haxe package path, `--service` and
`--extension-module` must be Ruby constant paths, `--template` must be a safe
forward-slash relative Rails template path, and `--locals` entries must use safe
Haxe field names and type references. Existing generated wrappers are not
overwritten unless `--force` is explicit.

Use discovery as an advisory report before choosing wrappers:

```bash
bin/rails generate hxruby:adopt --discover
```

Discovery prints candidate Ruby constants and ERB templates but does not write guessed contracts.

Schema adoption uses the same discover-first workflow for the current
Rails-owned database snapshot:

```bash
bin/rails generate hxruby:adopt --schema --discover
bin/rails generate hxruby:adopt --schema --models Todo,User
```

The generated Haxe models are typed contracts over conventional `db/schema.rb`
snapshots; Rails still owns the database, historical migrations, and
`bin/rails db:migrate`. `structure.sql`, unsafe table/column names, and Haxe
field-name collisions fail closed. Decimal precision/scale from `db/schema.rb`
is preserved as checked `@:railsColumn` metadata. Ambiguous associations are
emitted as review comments instead of guessed `belongsTo` metadata, and
unsupported DB types fail unless `--allow-dynamic` is explicit. A `json` or
`jsonb` column gets a typedef without keys, for example `PostMeta`, where you
declare the keys that your code reads.

- **The primary key** has the type of the table: `id:String` for `id: :uuid`. A
  table without one key column gives a model without `id`.
- **PostgreSQL types:** `uuid`, `citext`, `ltree`, `macaddr` and `enum` are
  `String`, and `timestamptz` is a `TimeWithZone`. A column with `array: true` is an
  `Array`, for example `Array<String>`.
- **A computed column** (`t.virtual`) has the type of its value and a comment,
  because Rails cannot write it.

### Rails-owned models

When `app/models/post.rb` exists and RailsHx did not generate it,
`hxruby:adopt --schema --models Post` writes a Rails-owned model contract. The
contract is an `extern` class with `@:railsModel`:

<!-- unchecked: test/fixtures/rails_owned_model compiles this contract in test:active-record-model. -->
```haxe
package models;

import rails.ActiveRecord.HasMany;

@:railsModel("posts")
@:railsTimestamps
extern class Post extends rails.active_record.Base<Post> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false})
	public var title:String;

	@:railsColumn({nullable: false, defaultValue: false})
	public var isPublished:Bool;

	// Added by hand: an association that app/models/post.rb already declares.
	@:hasMany({inverseOf: "post"})
	public var comments:HasMany<Comment>;

	// Added by hand: a method that app/models/post.rb defines.
	public function headline():String;
}
```

`extern` is the Haxe keyword for a class that exists in the target, where Haxe
only declares its shape. RailsHx reuses it instead of a Rails-only marker. The
compiler emits no Ruby for the class, and no manifest entry claims
`app/models/post.rb`.

Haxe controllers, views, services, and tests use the contract like any RailsHx
model:

<!-- unchecked: test/fixtures/rails_owned_model compiles this query in test:active-record-model. -->
```haxe
var posts = Post.where({isPublished: true})
	.includes(Post.a.comments)
	.order(Post.f.title.asc())
	.limit(20)
	.toArray();
```

The generated Ruby names the Rails class by its constant:

```ruby
posts = Post.where(is_published: true).includes(:comments).order(title: :asc).limit(20).to_a()
```

Rules of the mode:

- Columns come from the checked schema snapshot. A column or field ref that
  the contract does not declare is a Haxe compile error. Run the generator
  again with `--force` after a schema change, then add your hand-written
  associations and method signatures again.
- Declare existing associations with `@:belongsTo`, `@:hasMany`, or `@:hasOne`
  to get `Post.a.*` refs and typed readers. The Ruby class must declare the
  same association: see [Check The Contracts](#check-the-contracts).
- Declare a Ruby-defined method as a signature without a body.
- A method body, a field initial value, a callback (`@:beforeSave`,
  `@:railsCallback`, ...), `@:validates`, `@:railsEnum`, `@:railsScope`, and
  `@:railsDefaultScope` need an emitted model. Each is a compile error that
  names the Rails-owned mode. Write them in `app/models/post.rb`.
- `@:railsClassMacro` and `@:devise` write one line in an emitted model. On a
  Rails-owned model they write nothing, and the compiler reports it. Write the
  Ruby macro in `app/models/post.rb`:

  <!-- error: rails-owned-class-macro -->
  ```text
  Warning : [RHX2046] @:railsClassMacro adds nothing to app/models/user.rb: User is a Rails-owned model (`extern` with @:railsModel), so RailsHx emits no Ruby for it. Call `acts_as_list` in that file and remove the metadata here.
  ```

- `inline` members are allowed, because Haxe expands them at the call site.
- To move the model to Haxe later, remove `extern` and delete
  `app/models/post.rb` in the same change (or compile once with
  `-D railshx_force_output_ownership`).

`@:rubyNoEmit` is not the right tool here: it marks a type that has no Ruby
constant at all, and the compiler rejects it together with `@:railsModel`.

#### Check The Contracts

Haxe trusts the contract. When somebody renames an association in
`app/models/post.rb` or drops a column, the Haxe code still compiles, and it fails
in Rails. This task compares each contract with the running app:

```bash
bundle exec rake hxruby:models            # prints the report
STRICT=1 bundle exec rake hxruby:models   # fails when it finds a problem, for CI
```

```text
[hxruby:models] note: Book: Haxe does not name these associations: loans
[hxruby:models] Book.subtitle: the column can be NULL, and the Haxe type is not Null<...>
[hxruby:models] Book.editor: the class is Author, and Haxe has Shelf
[hxruby:models] Book.chapters: the model has no such association
[hxruby:models] 3 problems
```

The task compiles the Haxe code, starts the app, and asks Rails for its models. So
it also sees an association from a concern or a gem. It needs a database with the
current schema, and it changes no source file.

- For a model: the class and the table.
- For a column: that it exists, and that a column with NULL has a `Null<...>` type.
- For an association: its kind, its class, `optional`, `polymorphic`, and the options
  `foreignKey`, `primaryKey`, `as` and `through` when the contract names them.
- What only Ruby declares is a note, because a contract can be a part of the model.

The task does not compare the type of a column or the signature of a method. The
compiler writes the contracts to `.railshx/models.haxe.json` for it.

Historical migrations can be inventoried without translation:

```bash
bin/rails generate hxruby:adopt --migrations --discover
```

That report classifies Rails-owned versus RailsHx-owned migration files. It
also prints each source digest, migration version, transaction marker, body
form, comment count, and first unsupported structural construct. Duplicate
timestamps and classes remain explicit. The inventory rejects links,
non-regular files, oversized input, invalid UTF-8, and NUL bytes. It parses
source without loading or running it. Prefer schema adoption for current model
contracts; keep old Rails migrations as history.

For one migration in the admitted two-operation catalog, use the no-write
compiler dry-run. It needs `gem "prism", "1.9.0", group: :development` in the
application Gemfile; `hxruby` does not install Prism:

```bash
bin/rails generate hxruby:adopt \
  --migrations \
  --from db/migrate/20260824000000_add_status_to_widgets.rb \
  --dry-run

bundle exec rake hxruby:gen:adopt \
  MIGRATIONS=1 \
  FROM=db/migrate/20260824000000_add_status_to_widgets.rb \
  DRY_RUN=1
```

The dry-run follows the
[`migration adoption authority contract`](railshx-migration-adoption-authority.md).
It does not execute source Ruby. It renders Haxe, compiles it in a temporary
directory, reparses the generated Ruby with the same closed grammar, and shows
the verified Ruby diff. The application stays unchanged. The selected Ruby
migration remains authoritative until a reviewed ownership transfer succeeds.

After review, `--transfer` with the `candidate`, `source-sha256`,
`haxe-sha256`, and `generated-ruby-sha256` values of the report moves that one
migration to RailsHx ownership. It writes the Haxe source, the generated Ruby
migration, and the manifest as one journaled operation, and it stops before
any write when a file differs from the review. `--force` is refused. After a
crash, `bin/rails generate hxruby:adopt --migrations --recover` restores the
Rails-owned files or finishes the transfer; until then, compiles and
generators stop. See
[Ownership transfer](railshx-migration-adoption-authority.md#ownership-transfer).
When a later compile would change the transferred migration (`RHX2025`),
`--review-rewrite` with the same `--from` checks the new generated Ruby
without writing and prints the rewrite define only when it performs the
recorded operations; see
[Rewrite review](railshx-migration-adoption-authority.md#rewrite-review).

## Install Into An Existing App

`bin/rails generate hxruby:install` is safe to run in an app that already has
its own JavaScript, stylesheets, layout, routes, and agent files. It checks
every target before it writes, so it either completes or writes nothing, and
a second run changes nothing.

- It never replaces a Rails-owned file, with or without `--force`.
- `config/importmap.rb` gets two pins below a marker comment. No other
  Rails-owned file is changed.
- For `app/javascript/application.js`, `AGENTS.md`, `CLAUDE.md`, and
  `hxformat.json` it prints the line to add.
- A Rails-owned `config/routes.rb` and `app/views/layouts/application.html.erb`
  stay Rails-owned. The starter controller renders inside your layout, and you
  add its route in Ruby.
- It writes `config/initializers/railshx_autoload.rb`, the Zeitwerk wiring for
  `app/lib/railshx/**`. You do not edit `config/application.rb`, and
  `bin/rails zeitwerk:check` passes after the first compile.

[Generator Workflows](railshx-generator-workflows.md#install) has the rule for
each file.

## Generator Design

RailsHx public generators are Ruby-native because they run inside Rails projects, package with the `hxruby` gem, and should feel like normal Rails tooling. Prefer `bin/rails generate hxruby:*` inside Rails apps. This mirrors the PhoenixHx split: host-app scaffolding is implemented as Mix tasks, while Haxe project creation is a separate bootstrap path.

Haxe->Ruby self-hosted generators may be useful later for dogfooding and greenfield project creation, but they should not be required for gradual adoption in an existing Rails app. A Rails team should be able to install the gem, run a rake task, and receive Haxe contracts around existing Ruby/ERB without installing extra Node generator code or rewriting Rails-owned source.

## Ruby Consumes Generated Haxe

Generated Haxe services/classes are normal Rails constants under
`app/lib/railshx/generated`. For example, `services.TypedStats` is written to
`app/lib/railshx/generated/services/typed_stats.rb`. (`app/haxe_gen` is the
legacy layout. The compiler uses it only when the build sets
`reflaxe_ruby_rails_output_root`.)

```erb
<%= Services::TypedStats.summary(["legacy shell", "typed service"]) %>
```

Generated HHX partials are normal Rails partials:

```erb
<%= render partial: "typed_widgets/summary", locals: {
  title: "HHX island rendered from ERB",
  count: 2,
  note: Services::TypedStats.confidence_label
} %>
```

Ruby callers do not need a RailsHx adapter. If a generated Haxe API needs a nicer Ruby-facing surface, add a small stable facade rather than exposing unstable internal names.

## Example App

`examples/rails_interop_app` demonstrates four adoption paths:

- Haxe shell renders a legacy ERB partial through `Template.existing`.
- Haxe controller calls a legacy Ruby service through a typed extern.
- Legacy ERB shell renders a RailsHx-generated HHX partial.
- Legacy ERB calls a generated Haxe service as a normal Ruby constant.

Run the smoke lane:

```bash
npm run test:rails-interop
npm run test:rails-adopt-generator
npm run test:yard-adopt-generator
```

The smoke compiles Haxe, checks the generated artifacts, and compiles each negative fixture in `examples/rails_interop_app/negative` (a missing partial local, a missing ERB file, a misspelled `BadgeTone`, a String price passed to the Ruby service), each of which must fail with the error it names. It then materializes `test/.generated/rails_interop` from the committed Rails-owned files under `examples/rails_interop_app/rails` (Ruby, ERB, a hand-written `Product` model with its schema, routes and request tests) and runs the request tests when the local Rails bundle is available. In these tests, the generated `ProductsController` creates, updates and reads `Product` rows in SQLite.

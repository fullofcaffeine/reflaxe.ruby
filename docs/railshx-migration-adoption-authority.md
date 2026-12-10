# RailsHx migration adoption authority

Status: accepted contract. The bounded inventory, private closed parser,
no-write compiler dry-run, and SQLite database parity gate are implemented.
Ownership transfer is not implemented.

This contract defines how RailsHx can inspect and prepare one Rails-owned
migration for review. It does not authorize broad migration import, history
inference, or ownership transfer.

## Source authority

The selected Ruby file remains authoritative until an ownership transfer
finishes successfully. Current models, `db/schema.rb`, and database metadata
cannot replace that historical source.

RailsHx must never load, require, evaluate, or run the selected file during
inventory, parsing, or translation. It can run the original migration only in
a separate disposable database test.

The existing `MigrationOperation` family remains the public semantic boundary.
The existing Ruby compiler remains the only Ruby emitter. Adoption must not add
a general migration IR or a second emitter.

## One-file input boundary

The initial parser accepts one explicit path under `db/migrate`. It does not
scan and translate a directory.

The selected input must meet all these rules:

- The path is relative to the Rails application root.
- Its normalized path stays inside `db/migrate`.
- The file name has a 14-digit timestamp and a segmented snake-case migration
  name. Each segment starts with a lowercase letter and can then contain
  lowercase letters or digits.
- The path resolves to one regular file, not a link or special file.
- The file is at most 1 MiB and contains valid UTF-8 without NUL bytes.
- The parser reads the exact bytes once and records their SHA-256 digest.

Any path, size, encoding, or file-type failure rejects the input before
parsing. The tool must not follow a changed link or alternate path.

## Closed initial Ruby grammar

The complete file must match this shape:

```ruby
class AddStatusToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :status, :string, default: "pending", null: false
    add_index :widgets, :status, name: "index_widgets_on_status"
  end
end
```

The initial grammar permits:

- blank lines and Ruby line comments;
- one top-level class with no namespace;
- the exact superclass `ActiveRecord::Migration[7.1]`;
- one parameterless instance method named `change`;
- one or more sequential bare calls from the initial operation catalog;
- symbol literals for table, column, and column-type names;
- string and Boolean literals for the admitted options;
- safe snake-case database names and a CamelCase class matching the file name.

The parser rejects the complete file when any other syntax appears. Rejected
forms include extra classes, modules, methods, receivers, variables, other
constant references, interpolation, branches, loops, blocks, rescue, callbacks,
SQL, and helper calls.

The parser uses exact Prism `1.9.0` with the Ruby `3.3` syntax profile. Its
identity is `railshx-migration-prism-v1`. The catalog identity is
`railshx-migration-catalog-v1`. There is no fallback parser.

Prism is an opt-in development dependency of migration adoption. The `hxruby`
gem does not declare it, because an exact pin on the gem would stop every
application that needs another Prism version from bundling `hxruby`. An
application that uses the parser adds the exact version to its own Gemfile:

```ruby
gem "prism", "1.9.0", group: :development
```

The parser activates that exact version only when it parses a selected file.
When the gem is missing, or when another Prism version is active, the parser
rejects the file before it reads any syntax. The diagnostic code is
`parser_unavailable` or `parser_version`, and the message gives the Gemfile
line. `MigrationParserProfile::PRISM_VERSION` is the one source for the
version, the Gemfile line, and the diagnostic. The generators do not edit the
application Gemfile, which stays Rails-owned.

Exhaustive Prism node validation owns the grammar. Narrow token checks reject
forms such as semicolons, heredocs, embedded documents, and `__END__` sections.
Regular expressions do not establish the Ruby grammar.

## Initial operation catalog

The first catalog contains only these operations:

| Ruby source | Existing Haxe operation | Admitted values |
| --- | --- | --- |
| `add_column` | `AddColumn` with `StringColumn` | One table symbol, one column symbol, exact type `:string`, optional string `default`, and optional Boolean `null` |
| `add_index` | `AddIndex` | One table symbol, one column symbol, and one required literal `name` |

The parser accepts one or more calls from this catalog. Calls can repeat and
can occur in either order. It preserves their source order. It rejects unknown
options, duplicate options, splats, arrays, computed values, and overloaded
call shapes.

One admitted form cannot be adopted yet. The parser accepts an explicit
`null: true` on `add_column`, but the compiler omits that option because it is
the Rails default. The generated Ruby then does not parse back to the same
normalized operation, and the dry-run stops with "generated Ruby operations
differ from the admitted source". Rails treats the two forms alike, so this is
a refusal and not a behavior difference. The parity gate keeps one fixture for
it under `migrations/refused_round_trip`.

This catalog exists to prove one tracer migration. Later work can add one
operation shape at a time with focused static and runtime evidence.

## Comment policy

Comments are parsing trivia, not adopted semantics. The dry-run report must
count source comments and state that generated Haxe omits them.

The initial grammar rejects shebangs and Ruby magic comments, including
encoding and frozen-string directives. This keeps comments from changing how
the admitted source parses or behaves.

An author can restore useful comments during review. RailsHx must not guess
which comments describe behavior, ownership, or obsolete history.

## Compatibility and adapter profiles

`ActiveRecord::Migration[7.1]` is the first source compatibility profile. It
defines the admitted superclass and operation meanings. It is not a claim that
RailsHx supports every Rails 7.1 migration form.

| Profile | Initial role | Publication state |
| --- | --- | --- |
| ActiveRecord migration 7.1 with Rails/ActiveRecord 8.1.4.1 and the `sqlite3` gem 2.10.2 | Static round trip and first behavioral oracle | Static dry-run qualified; database behavior qualified for the parity fixtures only |
| ActiveRecord migration 7.1 with PostgreSQL | Later adapter oracle (`haxe_ruby-zsf.9`) | Disabled and unclaimed |
| ActiveRecord migration 7.1 with MySQL | Later adapter oracle (`haxe_ruby-zsf.9`) | Disabled and unclaimed |

The SQLite profile separates source compatibility from execution. Rails 8.1.4.1
executes a migration that declares the 7.1 compatibility API. The versions come
from the reference bundle lock at `examples/todoapp_rails/build/rails`, which
the parity gate uses. The gate stops if that bundle does not provide the Rails
version in `lib/hxruby/support_matrix.json`. A portable claim requires separate
PostgreSQL and MySQL proof with exact pins.

## Dry-run contract

Dry-run is the only permitted public translation mode until recoverable
ownership transfer has independent tests. The existing
`hxruby:adopt --migrations --discover` command remains an inventory report. It
does not translate migrations.

One explicit source can use the no-write review command. The command needs
the exact Prism gem in the application bundle, as the parser section describes:

```bash
bin/rails generate hxruby:adopt \
  --migrations \
  --from db/migrate/20260824000000_add_status_to_widgets.rb \
  --dry-run
```

The inventory reads each top-level `.rb` entry under `db/migrate` once as
bounded UTF-8 source data. It reports the safe relative path, SHA-256 digest,
timestamp, class names, migration version, transaction marker, body form,
comment count, ownership, and first unsupported structural construct. It
rejects links, non-regular files, NUL bytes, invalid UTF-8, and files over 1
MiB. It uses Ruby's syntax tree for structural facts and never loads or runs
the migration source.

The implemented dry-run does all of the following:

1. Read and parse one selected Ruby file without execution.
2. Build one private immutable candidate from admitted source facts.
3. Render Haxe that uses existing `MigrationOperation` values.
4. Compile that Haxe through the existing Ruby compiler in a temporary root.
5. Parse the generated Ruby with the same closed grammar.
6. Compare normalized operation order, values, and options.
7. Show the Haxe output, Ruby diff, omissions, and all profile identities.

Dry-run must not modify the application, migration file, ownership manifest,
or generated-output tree.

The report includes the selected source and candidate identities, exact source,
Haxe, and generated-Ruby digests, parser and catalog identities, the Haxe
compiler version, the generated Haxe source, comment omissions, normalized
operation parity, and a complete-file Ruby diff. It fails before printing a
candidate if input admission, Haxe compilation, generated-output parsing, or
normalized parity fails.

## Candidate and provenance

The private parser candidate records only facts needed for later translation:

- normalized source path and exact source SHA-256;
- migration timestamp, class, and compatibility profile;
- admitted operations with source spans;
- comment count and omission notice;
- parser, parser-version, Ruby-syntax, and catalog identities; and
- a candidate identifier derived from the versioned source path, source digest,
  parser identity, and catalog identity.

The parser candidate does not contain generated Haxe, generated Ruby, compiler,
or adapter hashes. The dry-run result owns the Haxe source, generated Ruby,
compiler version, and their digests. A
rejection returns one located diagnostic and no partial candidate. The
candidate is not a public general-purpose migration representation.

## Behavioral tracer

The first fixture adds a `status` string column and a named index to `widgets`.
The column uses a literal default so old and new row behavior can be compared.

The original Ruby and generated Ruby run against separate disposable SQLite
databases. The test compares:

- final columns, types, defaults, nullability, and indexes;
- an existing row and a row inserted after migration;
- the recorded migration version;
- the second-run skip behavior;
- the complete rollback state.

The static round trip and runtime comparison are independent oracles. A parser
snapshot or generated-text golden alone cannot qualify adoption behavior.

### SQLite parity gate

`npm run test:migration-adoption-parity` is the runtime comparison. It is
mandatory in `npm run test:rails-runtime`, which CI runs on each supported Ruby
branch. Without the reference bundle it prints a skip message; `REQUIRE_RAILS=1`
installs the bundle and makes every failure fatal.

The fixtures are in `test/fixtures/migration_adoption_sqlite_parity`. The gate
builds three small Rails applications under
`test/.generated/migration_adoption_sqlite_parity` and deletes them before each
run:

| Application | Contents |
| --- | --- |
| `original` | A Rails-owned baseline migration and the four original catalog migrations |
| `adopted` | The same baseline, the Haxe from the dry-run, and the `db/migrate` files that one ordinary compile emits from that Haxe |
| `refused` | Four migrations that adoption must reject |

The four adopted migrations cover the tracer, `add_column` alone, `add_index`
alone, and one ordering case. The `add_column` case has no options, a default
alone, an empty default, both options in the other order, and a default with
quotes, a backslash, a non-ASCII letter, and `#{`. The ordering case alternates
between two tables and has two indexes that need a column from an earlier call
in the same migration.

The gate does these steps:

1. Reject each migration in `refused`. Three stop in the parser with the
   expected diagnostic code, and a compiler stand-in proves that compilation
   did not start. One stops at the round trip. The application tree does not
   change and no database file exists afterwards.
2. Run the dry-run for each migration in `original` and check that the
   application did not change.
3. Compile the Haxe output into `adopted`. The emitted bytes must equal the
   generated Ruby and digest from the dry-run, and must differ from the
   original file.
4. Run the same `bin/rails` task in both applications and compare them after
   each one: the baseline, each migration in timestamp order, a second
   `db:migrate`, `db:migrate:redo`, one `db:rollback` for each adopted
   migration, and a last `db:migrate`.

After each task the gate reads both databases with the `sqlite3` gem, not with
ActiveRecord. It compares these values:

- `sqlite_master` rows, `PRAGMA table_info`, `PRAGMA index_list`, and
  `PRAGMA index_info` for each table;
- each row of the two data tables;
- the versions in `schema_migrations`;
- the bytes of the `db/schema.rb` that Rails wrote; and
- which migrations Rails reported, and in which direction.

No compared value depends on the run. The gate leaves out the rows of the Rails
bookkeeping tables, because they hold timestamps. It also leaves out the call
lines that Rails prints, because adoption writes options in one fixed order.

Absolute checks keep the comparison from passing when both sides do nothing.
They cover the `status` column and index, the defaults in an existing row and
in a new row, the unchanged database after the second `db:migrate`, and the
baseline schema, `db/schema.rb`, and rows after the full rollback.

The gate does not prove these things:

- behavior on PostgreSQL, MySQL, or another SQLite adapter version;
- behavior on large tables, under concurrent writes, or with locks;
- failure parity, such as a required column without a default on a table that
  has rows;
- any operation, option, or column type outside the catalog;
- adoption of a migration that has an explicit `null: true`; or
- ownership transfer, which does not exist.

## Future ownership handoff

A future transfer must require the reviewed candidate identifier and source
digest. It must re-read every input immediately before any mutation.

The transfer must fail if source, destination, manifest, compiler, parser,
catalog, or generated bytes differ from the reviewed candidate. Generic
`--force` cannot bypass any mismatch.

The transfer must stage the Haxe source, generated Ruby, and ownership manifest
together. It can mark RailsHx ownership only after a recoverable commit of all
three artifacts.

If interruption recovery and rollback are not proven, the feature must remain
dry-run-only. The Rails-owned source must stay unchanged after every failed
attempt.

## Compiler drift

The ownership manifest binds an adopted migration to its reviewed Haxe and Ruby
digests. A later compiler that produces different Ruby must stop before writing
the historical migration.

The diagnostic must identify the migration and require review. A separate
review flow can accept new generated bytes only after static equivalence and
the applicable runtime oracle pass again.

RailsHx must never rewrite an adopted historical migration silently. This rule
applies even when the Haxe source and original candidate digest did not change.

## Claim boundary

The focused parser and real compiler tracer justify one private, closed grammar
and one deterministic no-write dry-run for the two-operation catalog. The
SQLite parity gate adds database behavior for its fixtures on one exact Rails
and `sqlite3` pair. Together they do not prove adapter parity, recoverable
ownership transfer, or broad migration adoption.

Public documentation must avoid broad phrases such as "infer migration
history" or "import Rails migrations." Each future claim must name its exact
grammar, operation catalog, compatibility profile, adapter profile, and runtime
evidence.

See the retained architecture decisions in
[`reviews/railshx-migration-history-oracle-disposition.md`](reviews/railshx-migration-history-oracle-disposition.md)
and the parser-specific review disposition in
[`reviews/railshx-migration-parser-oracle-disposition.md`](reviews/railshx-migration-parser-oracle-disposition.md).

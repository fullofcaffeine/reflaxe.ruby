# RailsHx migration adoption authority

Status: accepted contract. The bounded inventory, private closed parser,
no-write compiler dry-run, SQLite database parity gate, digest-bound
ownership transfer with crash recovery, the compiler drift stop for
transferred migrations, and the no-write rewrite review that checks new
generated Ruby before the rewrite define accepts it (see
[Compiler drift](#compiler-drift)) are implemented.

This contract defines how RailsHx can inspect and prepare one Rails-owned
migration for review, and how one reviewed migration moves to RailsHx
ownership. It does not authorize broad migration import or history inference.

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

Each rejection has one of these codes. The parser stops at the earliest one in
the file, writes nothing, and never runs the source.

| Code | The file has |
| --- | --- |
| `parser_unavailable` | the `prism` gem is missing |
| `parser_version` | another Prism version is active |
| `syntax_error` | the file is not valid Ruby `3.3` |
| `parser_warning` | Prism gives a warning, for example for an option that is written twice |
| `source_too_deep` | the nesting is too deep to parse safely |
| `byte_order_mark` | a UTF-8 byte-order mark |
| `shebang` | a `#!` line |
| `magic_comment` | a Ruby magic comment, such as `# frozen_string_literal: true` |
| `semicolon` | a semicolon |
| `heredoc` | a heredoc |
| `embedded_document` | a `=begin` comment |
| `data_section` | an `__END__` section |
| `program_structure` | no class, or code before it |
| `top_level_structure` | a second class, a module, or other top-level code |
| `class_structure` | a class inside a namespace |
| `class_name_mismatch` | a class name that differs from the file name |
| `migration_superclass` | a superclass other than `ActiveRecord::Migration[7.1]` |
| `class_body` | anything but one method in the class: `up` and `down`, helpers, constants, `disable_ddl_transaction!` |
| `change_method` | a method other than `change`, or a `change` with parameters |
| `empty_change` | a `change` without an operation |
| `unsupported_statement` | a statement that is no call: a branch, a loop, an assignment, `rescue` |
| `receiver_call` | a call with a receiver or a block, such as `create_table ... do` |
| `unknown_call` | each other operation or helper, including `execute` |
| `missing_arguments` | a call without arguments |
| `add_column_arguments` | an `add_column` with too few or too many arguments |
| `add_index_arguments` | an `add_index` with too few or too many arguments |
| `column_type` | a column type other than `:string` |
| `missing_index_name` | an `add_index` without `name` |
| `database_name` | a table, column, or index name that is not segmented snake case |
| `symbol_literal` | a table, column, or type that is no plain symbol, such as a variable or an array |
| `keyword_options` | options in braces or in another form than keywords |
| `keyword_option` | a `**` splat, or a keyword that is not plain |
| `unknown_option` | an option outside the catalog, such as `limit` or `unique` |
| `duplicate_option` | an option that is written twice |
| `string_literal` | a string with interpolation, a computed string, or no string |
| `string_nul` | a string with a NUL character |
| `boolean_literal` | a `null` that is not `true` or `false` |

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

An explicit `null: true` on `add_column` is the same operation as no `null:`
option, because it is what Rails does without the option. The compiler does not
write it, so the generated Ruby is shorter than the source. The normalized
operations are equal, and the review diff shows the missing option.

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
| ActiveRecord migration 7.1 with Rails/ActiveRecord 8.1.4.1, PostgreSQL 17, and the `pg` gem 1.7.1 | Adapter oracle | Database behavior qualified for the parity fixtures only |
| ActiveRecord migration 7.1 with Rails/ActiveRecord 8.1.4.1, MySQL 8.4, and the `trilogy` gem 2.13.3 | Adapter oracle | Database behavior qualified for the parity fixtures only |

The SQLite profile separates source compatibility from execution. Rails 8.1.4.1
executes a migration that declares the 7.1 compatibility API. The versions come
from the reference bundle lock at `examples/todoapp_rails/build/rails`, which
the parity gate uses. The gate stops if that bundle does not provide the Rails
version in `lib/hxruby/support_matrix.json`.

The PostgreSQL and MySQL profiles come from
`npm run test:migration-databases`. It takes the adopted migrations of the
[SQLite parity gate](#sqlite-parity-gate), runs each original and the Ruby of
its dry-run on SQLite, PostgreSQL, and MySQL, and compares schema, database
catalog, rows, and versions after up, down, and up again. It calls the
ActiveRecord migration runner in one process, not `bin/rails`, and it does not
run the refused fixtures or `db:migrate:redo`. The same command compares
Haxe-authored migrations; see
[the generator workflows](railshx-generator-workflows.md#postgresql-mysql-and-sqlite).

## Dry-run contract

Dry-run is the review step. The only mode that writes is the
[ownership transfer](#ownership-transfer), and it needs the values of a
reviewed dry-run report. The existing `hxruby:adopt --migrations --discover`
command remains an inventory report. It does not translate migrations.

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
run. The application skeleton, the task runner, and the database reader are
`MigrationSqliteParity` in `lib/hxruby/generators/migration_sqlite_parity.rb`,
which the [rewrite review](#rewrite-review) uses too:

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

1. Reject each migration in `refused`. Each one stops in the parser with the
   expected diagnostic code, and a compiler stand-in proves that compilation
   did not start. The application tree does not change and no database file
   exists afterwards.
2. Run the dry-run for each migration in `original` and check that the
   application did not change.
3. Compile the Haxe output into `adopted`. The emitted bytes must equal the
   generated Ruby and digest from the dry-run, and must differ from the
   original file.
4. Run the same `bin/rails` task in both applications and compare them after
   each one: the baseline, each migration in timestamp order, a second
   `db:migrate`, `db:migrate:redo`, one `db:rollback` for each adopted
   migration, and a last `db:migrate`.
5. Transfer the tracer in a fourth application, replace its recorded Ruby
   with the bytes of an earlier compiler (same operations), and run the
   [rewrite review](#rewrite-review) with the reference bundle. Its database
   comparison must pass and it must print the define for the current bytes.
   The same comparison must fail for a candidate with another default. The
   application does not change.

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

- behavior on PostgreSQL or MySQL, which `npm run test:migration-databases`
  owns, or on another SQLite adapter version;
- behavior on large tables, under concurrent writes, or with locks;
- failure parity, such as a required column without a default on a table that
  has rows;
- any operation, option, or column type outside the catalog; or
- ownership transfer. The transfer writes the exact generated-Ruby bytes
  that the dry-run reports, and it has its own crash and recovery tests.

## Ownership transfer

One reviewed migration moves to RailsHx ownership with one command. The
command takes the four identity values of the reviewed dry-run report:

```bash
bin/rails generate hxruby:adopt \
  --migrations \
  --from db/migrate/20260824000000_add_status_to_widgets.rb \
  --transfer \
  --candidate <candidate> \
  --source-sha256 <source-sha256> \
  --haxe-sha256 <haxe-sha256> \
  --generated-ruby-sha256 <generated-ruby-sha256>

bundle exec rake hxruby:gen:adopt MIGRATIONS=1 TRANSFER=1 \
  FROM=db/migrate/20260824000000_add_status_to_widgets.rb \
  CANDIDATE=... SOURCE_SHA256=... HAXE_SHA256=... GENERATED_RUBY_SHA256=...
```

The transfer is all or nothing. Afterwards, RailsHx owns three files:

| File | After the transfer | Manifest entry |
| --- | --- | --- |
| `src_haxe/migrations/<Class>.hx` | The reviewed Haxe, with its first comment changed from the dry-run notice to a transfer notice | `kind: haxe_migration_source`, `source: hxruby:adopt` |
| `db/migrate/<file>.rb` | The reviewed generated Ruby, with the permission bits of the Rails file | `kind: rails_migration`, `source: @:railsMigration migrations.<Class>` |
| `.railshx/manifest.json` | The previous entries plus the two entries above | Not applicable |

The Ruby entry is the entry that the compiler records for the same file. An
ordinary compile therefore treats the migration as its own output, writes the
same bytes, and records the same entry. The build must compile the Haxe
class: the report asks for `import migrations.<Class>;` in the main class.
The two entries together mark the migration as transferred, so a compile
that would change or drop it stops (see [Compiler drift](#compiler-drift)).

### Checks before any write

The transfer derives every value again from the current files. It stops, and
changes no file, when one of these checks fails:

| Check | Refusal |
| --- | --- |
| No transfer is unfinished | `.railshx/migration-transfer` exists |
| The source passes the bounded reader | Path, link, size, encoding, or file-type failure |
| The source digest equals `--source-sha256` | The source changed after the review |
| RailsHx does not own the source | The manifest lists it, it starts with a RailsHx generated header, or `_GeneratedFiles.json` lists it |
| The candidate identity equals `--candidate` | The review belongs to another migration, or the parser or catalog identity changed |
| The rendered Haxe digest equals `--haxe-sha256` | This hxruby renders different Haxe |
| The written Haxe compiles to Ruby whose digest equals `--generated-ruby-sha256`, and that Ruby parses to the same operations | The compiler output changed after the review |
| The Haxe destination does not exist, and no manifest entry or Haxe migration names it, its timestamp, or its class | The destination is occupied |
| The manifest is a valid v1 manifest in a regular file | Invalid or linked manifest |
| `src_haxe`, `db/migrate`, and `.railshx` are real directories on one file system | Links, or a file system boundary that one atomic rename cannot cross |

The command line refuses `--force` with `--transfer` or `--recover`. A Boolean
flag does not prove which bytes a person reviewed. The `hxruby:migration`
generator already refuses an existing Rails-owned migration file with and
without `--force`.

The compiler force define `-D railshx_force_output_ownership` still replaces a
Rails-owned migration at an emitted path, because earlier 1.x releases did
and a build that relies on it must keep compiling. For a `db/migrate/` path
this is deprecated: the compile reports `RHX2020` as a warning that names this
transfer. `-D reflaxe_ruby_strict_migration_ownership` makes it the `RHX2020`
error, so the force define can no longer replace the migration. Without the
force define, a compile that emits the path of a Rails-owned migration stops
with `RHX2020` and names this transfer.

### Transaction steps

The transfer uses an undo journal in `.railshx/migration-transfer/`. That
directory is not under `db/migrate`, so Rails never loads a staged file.

1. Create `.railshx/migration-transfer/` exclusively and hold `flock` on its
   `lock` file. A second transfer stops here.
2. Write each after-file to `staging/<role>` and each existing before-file to
   `backup/<role>`. Sync each file and directory.
3. Write `journal.json` with state `prepared`, through a synced temporary file
   and one rename.
4. Read and hash every input again: the source through the bounded reader,
   the absent destination, the manifest bytes, and each staged and backup
   copy. A change stops the transfer. Nothing outside the working directory
   has changed at this point.
5. Create the missing destination directories.
6. Create the Haxe file with a hard link from its staged copy, which fails if
   the path exists, then remove the staged name.
7. Rename the staged Ruby over the Rails-owned migration.
8. Rename the staged manifest over the manifest, or link it into place when
   the application had no manifest. Ownership is recorded last.
9. Rewrite `journal.json` with state `committed`.
10. Remove the working directory.

Each step 5 to 8 syncs the changed directory. An ordinary error after step 3,
including an interrupt, rolls back at once in the same process and reports
it. A crash leaves the working directory for recovery.

### Journal format

```json
{
  "format": "railshx-migration-transfer-journal",
  "version": 1,
  "state": "prepared",
  "candidate": "<candidate identity>",
  "created_directories": [".railshx", "src_haxe", "src_haxe/migrations"],
  "targets": [
    {"role": "haxe", "path": "src_haxe/migrations/<Class>.hx", "before": null, "after": "<sha256>"},
    {"role": "ruby", "path": "db/migrate/<file>.rb", "before": "<sha256>", "after": "<sha256>"},
    {"role": "manifest", "path": ".railshx/manifest.json", "before": "<sha256 or null>", "after": "<sha256>"}
  ]
}
```

A `null` before-digest means that the file did not exist. `created_directories`
names the directories that the transfer created; recovery removes them only
when they are empty. Recovery accepts only this format. It rejects any other
version, state, role order, path, or digest shape, and an entry whose before
and after digests are equal.

### Recovery

```bash
bin/rails generate hxruby:adopt --migrations --recover
bundle exec rake hxruby:gen:adopt MIGRATIONS=1 RECOVER=1
```

Recovery takes the same lock without waiting, so it cannot roll back a
transfer that is still running. It then decides from the working directory
alone:

| Working directory | Meaning | Recovery |
| --- | --- | --- |
| Absent | No unfinished transfer | Reports `state: none` |
| No `journal.json` | The transfer stopped before step 3, or after step 9 while it removed its directory | Removes the working directory (`state: discarded`). It changes no other file. |
| Journal state `prepared` | The transfer did not commit | Restores each target that holds its after-bytes, in the reverse order of the transfer: the backup is renamed back, or a created file is removed. Then removes the created empty directories and the working directory (`state: rolled-back`). |
| Journal state `committed` | Every target holds its after-bytes | Removes the working directory (`state: completed`) |

Every target must hold exactly its recorded before-bytes or after-bytes.
Other content, a missing backup, a link, or an invalid journal stops recovery
without a change and names the file. The person then restores the Rails-owned
bytes from `backup/` by hand and removes the working directory. Each restore
is one rename or one removal, so a crash during recovery leaves each target at
its before-bytes or its after-bytes, and a second recovery continues.

While the working directory exists, other writers stop before they write:
every RailsHx compile (`RHX2021`), every generator write through the shared
writer, `hxruby:clean`, and another transfer. A compile in that window could
otherwise record ownership from a mixed state.

### Evidence

`npm run test:migration-ownership-transfer` holds the transfer contract:

- one transfer with the real Haxe compiler, followed by an ordinary compile
  of the application that keeps the migration bytes and manifest entries;
- the compiler force define with a Rails-owned migration: a deprecation
  warning that still replaces the file by default, and the `RHX2020` error
  with `-D reflaxe_ruby_strict_migration_ownership`;
- a compile refused while a transfer is unfinished;
- each command-line refusal, including `--force`;
- each mismatch with the review (source, candidate, Haxe, generated Ruby),
  each owned source, and each occupied destination, with an unchanged tree;
- source, destination, and manifest changes made after the journal, which
  the final check detects and rolls back;
- an ordinary error between two renames, rolled back in the same process;
- a crash at each step, with and without an existing manifest: after the
  lock, after staging, while the prepared journal is a temporary file, after
  the journal, after the final check, after the directories, while the Haxe
  file has two links, after each rename (the manifest rename is the last),
  while the committed journal is a temporary file, and after the commit;
- a crash during each rollback step, then a second recovery;
- a cleanup interrupted after the commit;
- recovery refusals for unproven bytes, an edited journal, and a held lock.

A crash is a real process death: a forked child calls `exit!` at the step, so
no `ensure` block and no in-process rollback runs. After recovery, each case
compares every file, permission mode, directory, and link of the application
with the before-state, or with the state of a completed transfer. No case
leaves a mixed state.

These limits remain:

- A test cannot cut power. The transfer syncs each file and directory for
  that case; the strength of a sync depends on the platform and file system.
- The transfer cannot lock files against other programs. Between the final
  check (step 4) and each rename, another program can still change a target.
- Fork-based crash tests run on Linux and macOS, the CI platforms.
- Transfer covers one migration in the dry-run catalog. It inherits every
  dry-run limit, and the SQLite parity gate is still the only database
  evidence.

## Compiler drift

A transferred migration is RailsHx output, and it is also history that
databases may already have run. RailsHx never rewrites or deletes it
silently. The rule applies even when the Haxe source and the original
candidate digest did not change, for example after a compiler upgrade.

### Which migrations are transferred

The transfer records two manifest entries (see the table in
[Ownership transfer](#ownership-transfer)). A `db/migrate/` entry is a
transferred migration when its `source` is `@:railsMigration migrations.<Class>`
and the manifest also lists `src_haxe/migrations/<Class>.hx` with
`kind: haxe_migration_source` and `source: hxruby:adopt`. Only a transfer
writes that Haxe entry; the `hxruby:migration` generator records
`source: hxruby:migration`. The rule needs no new manifest field, so it also
protects the transfers that the first release of the transfer made.

The `sha256` of the Ruby entry is the recorded digest. When the compiler
records the migration again, it keeps the `kind` and `source` of that entry,
so the pair stays intact when the Haxe class moves to another package.
`RailsOwnershipManifest.transferredMigrations` in the compiler and
`transferred_migration_outputs` in `lib/hxruby/generators/common.rb` apply
the rule. Both run the shared cases in
`test/rails_output_ownership/manifest_contract.json`.

### What the compiler refuses

A compile writes a transferred migration only with the recorded bytes: the
generated Ruby must have the recorded digest, and the file must still have
it. A missing file gets the recorded bytes again. In each other case the
compile stops before its first write. It reports `RHX2025`, then the
`RHX2021` summary:

| Case | Cause | What the compile would do without the stop |
| --- | --- | --- |
| The generated Ruby has another digest | The Haxe source changed, or the compiler generates other Ruby for the same source | Rewrite the migration |
| The file has another digest | Someone edited the file after RailsHx recorded it | Replace the edit |
| The compile does not emit the migration | The build no longer compiles the Haxe class | Drop the manifest entry, and delete the file if the previous `_GeneratedFiles.json` lists it, as Reflaxe does with stale output |

The first two cases are reported at the Haxe migration class. The message
gives the recorded digest, the new digest, and the first line that would
change:

<!-- error: transferred-migration-changed -->
```text
[RHX2025] RailsHx refuses to change transferred migration db/migrate/20260824000000_add_status_to_widgets.rb. .railshx/manifest.json records its Ruby with sha256 f144…3482, and databases may already have run that migration. This compile generates Ruby with sha256 eef1…c0dd. First difference, line 4: the file has `add_column :widgets, :status, :string, default: "pending", null: false`, this compile writes `add_column :widgets, :status, :string, default: "queued", null: false`. ...
```

`-D railshx_force_output_ownership` does not bypass this check.

### Repair

To keep the recorded history, restore the bytes:

- restore the Haxe source, or the compiler version, that generates the
  recorded Ruby;
- restore an edited migration file from version control;
- add `import migrations.<Class>;` to the main class again.

Put a schema change in a new migration.

To accept new bytes, run the [rewrite review](#rewrite-review), then compile
once with the digest that it prints. It is the digest that the `RHX2025`
error reports, and the error names the review command when only the
generated Ruby changed:

```bash
haxe build.hxml -D railshx_rewrite_transferred_migration=<generated-ruby-sha256>
```

The define accepts only generated Ruby with exactly that digest. Separate
several digests with commas. A value that is not a list of SHA-256 digests
stops the compile, because a Boolean define does not prove which bytes a
person reviewed. The compile writes the file, reports the rewrite as an
`RHX2025` warning, and records the new digest. Later compiles pass without
the define. A listed digest that no transferred migration needs gets an
`RHX2025` warning, so remove the define after the compile and do not keep it
in a build file.

The define records a decision; it does not prove it. The rewrite review
prints the define only when the new Ruby performs the recorded operations.
When the file was edited by hand, restore it from version control; the
review refuses an edited file.

### Rewrite review

```bash
bin/rails generate hxruby:adopt \
  --migrations \
  --from db/migrate/20260824000000_add_status_to_widgets.rb \
  --review-rewrite

bundle exec rake hxruby:gen:adopt MIGRATIONS=1 REVIEW_REWRITE=1 \
  FROM=db/migrate/20260824000000_add_status_to_widgets.rb
```

The review needs the exact Prism gem, as the dry-run does. It writes no file
in the application. It does these steps, and stops with a non-zero exit at the
first one that fails:

1. Refuse when a transfer is unfinished, when the file is not a transferred
   migration (see [Which migrations are transferred](#which-migrations-are-transferred)),
   or when the file no longer has the digest that the manifest records. Those
   recorded bytes are the history that databases may have run; without them
   there is nothing to compare with.
2. Compile the current `src_haxe/migrations/<Class>.hx` with the compiler of
   the dry-run in a disposable root, as the transfer did. The source must
   compile on its own, in package `migrations`, to the same `db/migrate` path.
3. Read the recorded Ruby and the candidate Ruby with the closed migration
   parser and compare their normalized operations: the same calls in the same
   order, with the same tables, columns, defaults, `null` options, and index
   names. Text that the parser does not keep, such as comments, blank lines,
   call parentheses, and the order of options, can differ. A candidate outside
   the grammar (for example a column type outside the catalog) cannot be
   compared and is refused.
4. Run the recorded Ruby and the candidate Ruby on two disposable SQLite
   databases with the machinery of the [SQLite parity gate](#sqlite-parity-gate):
   a synthesized baseline creates each changed table and the columns that its
   indexes need, then both sides run the same `bin/rails` tasks (the
   migration, rows before and after it, a second `db:migrate`,
   `db:migrate:redo`, `db:rollback`, and `db:migrate` again) and must leave
   equal schemas, rows, versions, and `db/schema.rb`. This runs with the
   application bundle (`BUNDLE_GEMFILE`, else the application `Gemfile`)
   frozen, with `RAILS_ENV=development` and no `DATABASE_URL`, only when that
   bundle loads Rails, ActiveRecord, and the `sqlite3` gem. Otherwise the
   report says `parity: skipped` with the reason, and the operations
   comparison is the only evidence.
5. Print the report: the digests, parser, catalog, and Haxe identities, the
   operation result, the parity result, and a line-by-line Ruby diff. The
   report ends with the exact `define: -D railshx_rewrite_transferred_migration=<sha256>`
   line only when the operations are equal and the database comparison passed
   or was skipped. When the operations differ, the report shows the operation
   difference and the Ruby diff, and the command exits non-zero. When the
   source compiles to the recorded bytes, the report says that no define is
   needed.

The review compiles with the defines of the dry-run. When the build of the
application compiles the migration with other defines, `RHX2025` can report
another digest than the review. The define then does not match, and the
compile stops again; review the bytes that the build generates instead.

The review does not prove behavior on PostgreSQL or MySQL, behavior of the
real schema and data of the application, or the equivalence of operations
outside the catalog. It inherits the other limits of the
[SQLite parity gate](#sqlite-parity-gate).

To retire a transferred migration on purpose, for example after you squash
old migrations into `db/schema.rb`, remove its two manifest entries in a
reviewed change. Without them the migration is ordinary compiler output
again. Delete the Haxe class and the migration file in the same change. To
keep the file as a Rails-owned migration instead, also remove its generated
header. A listed file that a compile no longer emits is deleted while it has
that header; without it, the compiler keeps the file (`RHX2040`).

### Cleanup and checks

`hxruby:clean` keeps a transferred migration and its manifest entry, and
removes the other compiler output. The path stays in `_GeneratedFiles.json`,
so the next compile accepts the file as its own output.

`hxruby:check` reports a transferred migration whose bytes differ from the
record as checksum drift, like other compiled files, and stops before it
compiles.

### Haxe-authored migrations

A Haxe-authored migration that was never transferred keeps the ordinary rule:
the compiler rewrites it when its output changes, `hxruby:clean` removes it,
and a build that no longer compiles its class deletes it. This is deliberate:

- Its Haxe source is the authority, and version control shows a change of
  the source and of the generated Ruby in the same review.
- The compiler cannot tell a migration that is still being written (edit,
  migrate, roll back, edit again) from one that deployed databases ran. A
  warning would fire in that ordinary loop. A refusal would stop builds that
  compile today, which the stable 1.x line does not allow.
- The `hxruby:migration` and `hxruby:model` generators write immutable
  operation snapshots, not references to model metadata, so a later model
  change does not change an existing migration.

### Evidence

`npm run test:migration-ownership-transfer` runs the real compiler after a
real transfer and proves each case:

- a changed Haxe source stops the compile, and the tree stays byte-identical;
  the force define, a Boolean define, and another digest do not pass;
- the reported digest writes the new bytes and records them with the
  transfer's kind and source, and a later compile without the define changes
  nothing; a leftover define gets the unused-digest warning;
- a hand edit of the migration stops the compile;
- `hxruby:clean` keeps the migration and removes other compiler output;
- a build without the class stops the compile while `_GeneratedFiles.json`
  lists the migration, and the migration stays.

`npm run test:migration-rewrite-review` proves the rewrite review:

- recorded bytes from an earlier compiler with the same operations: the
  review prints the define, `RHX2025` reports the same digest and names the
  review, and a compile with the define writes exactly the candidate;
- a changed default, an added column, and a removed index: the review shows
  the operation difference, prints no define, and exits non-zero; a column
  type outside the catalog is refused as not comparable;
- a hand-edited or missing migration file, a missing or linked Haxe source,
  an unfinished transfer, a Rails-owned migration, and a Haxe-authored
  migration that was never transferred: refused before any compile;
- the skipped database comparison without a bundle and with a bundle that
  has no Rails or `sqlite3` gem (Bundler cannot write a lockfile), and a
  failed comparison, which prints no define;
- the command-line options and the rake variables.

Each case compares the complete application tree before and after the
review. `npm run test:migration-adoption-parity` runs the review with the
real database comparison (see [SQLite parity gate](#sqlite-parity-gate)).

`npm run test:generator-common` proves that `hxruby:clean` keeps a
transferred migration and removes a Haxe-authored one, and both manifest
readers run the shared transfer cases (`npm run test:rails-output-ownership`
runs the compiler side).

## Claim boundary

The focused parser and real compiler tracer justify one private, closed grammar
and one deterministic no-write dry-run for the two-operation catalog. The
SQLite parity gate adds database behavior for its fixtures on one exact Rails
and `sqlite3` pair. The transfer tests justify one digest-bound, recoverable
ownership transfer of such a reviewed migration, and the compiler drift
tests justify that a compile cannot change or drop the transferred migration
without a digest-bound acceptance. The rewrite review justifies that new
generated Ruby performs the recorded catalog operations, with SQLite behavior
on a synthesized baseline when the bundle allows it; the define still
accepts any digest that a person passes. Together they do not prove adapter
parity, the equivalence of a rewrite on the real schema and data, or broad
migration adoption.

Public documentation must avoid broad phrases such as "infer migration
history" or "import Rails migrations." Each future claim must name its exact
grammar, operation catalog, compatibility profile, adapter profile, and runtime
evidence.

See the retained architecture decisions in
[`reviews/railshx-migration-history-oracle-disposition.md`](reviews/railshx-migration-history-oracle-disposition.md)
and the parser-specific review disposition in
[`reviews/railshx-migration-parser-oracle-disposition.md`](reviews/railshx-migration-parser-oracle-disposition.md).

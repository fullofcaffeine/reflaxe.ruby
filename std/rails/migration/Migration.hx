package rails.migration;

/**
	Marker base for Haxe-authored Rails migrations.

	`@:railsMigration(...)` classes are compile-time inputs. The Ruby compiler
	emits standard `db/migrate/*.rb` ActiveRecord migration artifacts from them.

	Options:
	- `models`: typed `@:railsModel` classes to create in this migration.
	- `knownModels`: typed `@:railsModel` classes used only for validation of
	  table and existing-column references. They are not emitted as `create_table`,
	  and they do not make historical `AddColumn` snapshots invalid just because
	  today's model metadata now contains that column.
	- `externalTables`: Rails-owned table names that should remain unchecked when
	  Haxe does not own their schema, such as legacy tables or engine tables.

	A migration without `models` or `knownModels` has no schema to check its
	names against. The compiler still compares its table names with the tables
	of the `@:railsModel` classes, the tables that Haxe migrations create, and
	the `externalTables` entries. A name that matches none of them but is one
	edit away from one, such as `"userz"` for `"users"`, is a warning
	(`RHX2013`); `-D reflaxe_ruby_strict_migration_tables` makes it an error.
	Other unknown names are taken to be Rails-owned tables.
**/
class Migration {}

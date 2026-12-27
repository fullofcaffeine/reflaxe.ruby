package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.rails.RailsMigrationForeignKeyLedger.RailsForeignKeyAddition;
import reflaxe.ruby.rails.RailsMigrationForeignKeyLedger.RailsForeignKeyEvent;
import reflaxe.ruby.rails.RailsMigrationForeignKeyLedger.RailsTableRebuild;

/** The events of one migration, as `RailsMigrationForeignKeyLedger.events` lists them. **/
typedef RailsSqliteRebuildHistory = {
	final timestamp:String;
	final source:String;

	/** True when the migration declares `disableDdlTransaction: true`. **/
	final disableDdlTransaction:Bool;

	final events:Array<RailsForeignKeyEvent>;
}

private typedef LiveDeleteAction = {
	final key:RailsForeignKeyAddition;
	final parent:String;
	final migration:RailsSqliteRebuildHistory;
}

/**
	Finds a table rebuild on SQLite that an `ON DELETE` action turns into data
	loss.

	Why: Rails' SQLite adapter runs most column and constraint changes through
	`alter_table` (ActiveRecord 8.1, `connection_adapters/sqlite3_adapter.rb`).
	It copies the table, drops the old one, and renames the copy. It wraps the
	copy in `disable_referential_integrity`, which sets `PRAGMA foreign_keys =
	OFF`, but SQLite ignores that pragma inside a transaction, and a migration
	runs inside one by default. Dropping a table with rows then fires the
	`ON DELETE` action of each foreign key that points at it. The todoapp lost
	every todo this way: `fk_todos_users` had `onDelete: Cascade`, and a later
	`change_column_null :users` rebuilt `users` (haxe_ruby-fj0j.34).

	What: `check` replays the foreign keys of all migrations in timestamp
	order and reports an operation that rebuilds a table while a foreign key
	with `onDelete: Cascade` (child rows are deleted) or `onDelete: Nullify`
	(their key column is set to NULL) points at it. A rebuild on rollback
	counts too: rolling back `AddColumn` runs `remove_column`.

	These cases are not reported, because they do not lose rows:

	- `onDelete: Restrict` and a key without an `ON DELETE` action;
	- a migration with `disableDdlTransaction: true`, where the pragma works;
	- a foreign key from a table to itself: the first copy has no foreign keys,
	  so the drop deletes only rows that are copied already.

	The check prefers silence to a false report, as the duplicate check does:
	a removal clears every matching key, raw SQL clears all of them, and a
	`Reference` whose table Rails derives is matched only for a regular
	plural (`user` to `users`).

	PostgreSQL and MySQL change a table in place. The report is a warning, and
	`-D reflaxe_ruby_no_sqlite_migrations` turns it off for an application
	that never runs its migrations on SQLite.
	`-D reflaxe_ruby_strict_sqlite_cascade_rebuilds` makes it an error.
**/
class RailsMigrationSqliteRebuilds {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_sqlite_cascade_rebuilds";
	public static inline final NO_SQLITE_DEFINE = "reflaxe_ruby_no_sqlite_migrations";

	/**
		Replays `migrations` in timestamp order and reports each rebuild of a
		table that a live `Cascade` or `Nullify` foreign key points at.

		Call it once, when every migration of the compilation is known.
	**/
	public static function check(migrations:Array<RailsSqliteRebuildHistory>):Void {
		if (Context.defined(NO_SQLITE_DEFINE)) {
			return;
		}
		var ordered = migrations.copy();
		ordered.sort((a, b) -> a.timestamp < b.timestamp ? -1 : a.timestamp > b.timestamp ? 1 : 0);
		var live:Array<LiveDeleteAction> = [];
		for (migration in ordered) {
			for (event in migration.events) {
				switch (event) {
					case Add(key):
						var parent = parentTable(key);
						if ((key.onDelete == "Cascade" || key.onDelete == "Nullify") && parent != null && parent != key.fromTable) {
							live.push({key: key, parent: parent, migration: migration});
						}
					case Remove(fromTable, toTable):
						live = live.filter(entry -> entry.key.fromTable != fromTable || (toTable != null && entry.parent != toTable));
					case Unknown:
						live = [];
					case Rebuild(rebuild):
						var actions = live.filter(entry -> entry.parent == rebuild.table);
						if (actions.length > 0 && !migration.disableDdlTransaction) {
							report(rebuild, migration, actions);
						}
				}
			}
		}
	}

	/** The table the key points at: its `toTable`, or the table that Rails derives from its `_id` column. **/
	static function parentTable(key:RailsForeignKeyAddition):Null<String> {
		if (key.toTable != null) {
			return key.toTable;
		}
		if (key.column == null || !StringTools.endsWith(key.column, "_id") || key.column.length < 4) {
			return null;
		}
		return RailsMigrationModelKeys.derivedTable(key.column.substr(0, key.column.length - 3));
	}

	static function report(rebuild:RailsTableRebuild, migration:RailsSqliteRebuildHistory, actions:Array<LiveDeleteAction>):Void {
		var when = if (!rebuild.onRollback) {
			"when it runs";
		} else if (!rebuild.onMigrate) {
			"when it is rolled back";
		} else {
			"when it runs and when it is rolled back";
		}
		var effects = [
			for (action in actions)
				action.key.fromTable
				+ (action.key.column == null ? "" : "." + action.key.column)
				+ " (ON DELETE "
				+ (action.key.onDelete == "Cascade" ? "CASCADE, added by " : "SET NULL, added by ")
				+ action.migration.source
				+ ") "
				+ (action.key.onDelete == "Cascade" ? "deletes every row of " + action.key.fromTable : "sets that column to NULL in every row")];
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_SQLITE_CASCADE_REBUILD)
			+ "@:railsMigration "
			+ rebuild.operation
			+ " rebuilds table \""
			+ rebuild.table
			+ "\" on SQLite "
			+ when
			+ ", and the foreign key "
			+ effects.join("; the foreign key ")
			+ ". Rails changes a SQLite table by copying it and dropping the old one; it turns foreign keys off for that, but SQLite ignores "
			+ "PRAGMA foreign_keys inside the migration transaction, so the drop fires the ON DELETE action. "
			+
			"Fix: remove onDelete from the foreign key and declare dependent: \"destroy\" (or \"nullify\") on the hasMany association, or add disableDdlTransaction: true to "
			+ migration.source
			+ ". PostgreSQL and MySQL do not rebuild the table: an app that never runs its migrations on SQLite can define "
			+ NO_SQLITE_DEFINE
			+ ".";
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, rebuild.pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", rebuild.pos);
		}
	}
}
#end

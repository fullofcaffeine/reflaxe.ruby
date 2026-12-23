package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay;

/** A table or column that an operation names and that the models of today do not have. **/
typedef RailsMigrationUnknownName = {
	final table:String;

	/** Null when the table itself is unknown. **/
	final column:Null<String>;

	final message:String;
	final pos:Position;

	/** True for a name that earlier releases accepted: the report is warning RHX2047. **/
	final isKey:Bool;
}

/** One migration and the names in it that wait for the history. **/
typedef RailsMigrationNameEntry = {
	final history:RailsMigrationHistoryEntry;
	final unknown:Array<RailsMigrationUnknownName>;
}

/**
	Judges the names in a migration by the schema of its time.

	Why: `knownModels` gives the columns of today. When `Todo.title` became
	`Todo.name`, an old migration that reads `title` stopped the compile, and
	the author had to edit a migration that had run.

	What: the operation checks collect each name that the models of today do not
	have. `check` replays the Haxe migrations in timestamp order. A name that
	the schema has when the migration starts is right. Any other name is
	reported as before.

	The history only ends a report, and never makes one. A table that a
	Rails-owned Ruby migration creates is not in the history, so the models of
	today still decide there. `externalTables` ends the check for such a table.

	See "Old Migrations And The Models Of Today" in
	`docs/railshx-generators-and-tasks-design.md`.
**/
class RailsMigrationNameHistory {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_migration_keys";

	/** Call it once, when every migration of the compilation is known. **/
	public static function check(migrations:Array<RailsMigrationNameEntry>, modelTypes:ClassType->RailsMigrationModelTypes):Void {
		if (!Lambda.exists(migrations, migration -> migration.unknown.length > 0)) {
			return;
		}
		var ordered = RailsMigrationSchemaReplay.inOrder([for (migration in migrations) migration.history]);
		var replay = new RailsMigrationSchemaReplay(modelTypes, ordered[0]);
		for (history in ordered) {
			var entry = Lambda.find(migrations, migration -> migration.history == history);
			// The schema before the migration: the operation checks know the names that the migration itself adds.
			for (unknown in entry.unknown) {
				if (!replay.has(unknown.table, unknown.column)) {
					report(unknown);
				}
			}
			replay.enter(history);
			replay.applyAll(history.operations);
		}
	}

	static function report(unknown:RailsMigrationUnknownName):Void {
		if (!unknown.isKey) {
			Context.error(unknown.message, unknown.pos);
			return;
		}
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_KEY_MISMATCH) + unknown.message;
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, unknown.pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", unknown.pos);
		}
	}
}
#end

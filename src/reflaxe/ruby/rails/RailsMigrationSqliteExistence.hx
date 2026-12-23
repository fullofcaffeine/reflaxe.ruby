package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.TypedExpr;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.RailsMigrationHistoryEntry;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.arguments;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.arrayItems;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.identifier;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.isBool;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.objectField;

/** What a constraint operation adds, in the words of the message. **/
private enum abstract ConstraintKind(String) to String {
	var ForeignKey = "foreign key";
	var CheckConstraint = "check constraint";
}

/** An operation whose `ifNotExists` Rails does not read on SQLite. **/
private typedef GuardedAddition = {
	final kind:ConstraintKind;
	final operation:String;
	final table:String;
	final pos:Position;
}

/**
	Finds `ifNotExists` on a constraint that Rails adds to SQLite anyway.

	Why: the SQLite adapter of Rails 8.1 rebuilds the table to add a foreign key
	or a check constraint, and it does not read `if_not_exists`. If the table
	already has the constraint, it then has two. Rails gives no error. Rails 8.2
	reads the option ("Honor `if_not_exists:` in SQLite3" in its changelog).

	What: `check` reports each such operation. It does not report one when the
	same migration first removes such a constraint from the table: that is the
	safe form, and it is the same on each database. A later migration that
	removes such a constraint is a repair, and ends the report too. The replay cannot tell whether the
	constraint exists, because a Rails-owned migration can have made it.

	`-D reflaxe_ruby_no_sqlite_migrations` turns the report off. `-D
	reflaxe_ruby_strict_sqlite_existence` makes it an error.
**/
class RailsMigrationSqliteExistence {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_sqlite_existence";

	/** Call it once, when every migration is known. `reported` lists the operations that another check reports. **/
	public static function check(migrations:Array<RailsMigrationHistoryEntry>, reported:Array<Position>):Void {
		if (Context.defined(RailsMigrationSqliteRebuilds.NO_SQLITE_DEFINE)) {
			return;
		}
		var places = [for (pos in reported) Std.string(pos)];
		var found:Array<GuardedAddition> = [];
		for (migration in RailsMigrationSchemaReplay.inOrder(migrations)) {
			found = read(migration.operations, [], found);
		}
		for (addition in found) {
			if (!places.contains(Std.string(addition.pos))) {
				report(addition);
			}
		}
	}

	/**
		Adds the operations of one migration to `found`, and returns the ones that
		no removal ends. `removed` holds the kind and the table of each removal.
	**/
	static function read(operations:Null<TypedExpr>, removed:Array<String>, found:Array<GuardedAddition>):Array<GuardedAddition> {
		for (operation in arrayItems(operations)) {
			var args = arguments(operation);
			var name = args.length == 0 ? null : RailsMigrationDefaults.enumConstructor(operation);
			var table = name == null ? "" : identifier(args[0]);
			var removes:Null<ConstraintKind> = null;
			var adds:Null<ConstraintKind> = null;
			switch (name) {
				case "Reversible" if (args.length == 2):
					found = read(args[0], removed, found);
				case "RemoveForeignKey" | "RemoveForeignKeyIfExists" | "RemoveForeignKeyExactly" | "RemoveForeignKeyByName" |
					"RemoveForeignKeyByNameIfExists" | "RemoveReference" | "RemoveReferenceIfExists":
					removes = ForeignKey;
				case "RemoveCheckConstraint" | "RemoveCheckConstraintIfExists":
					removes = CheckConstraint;
				case "AddForeignKey" if (args.length == 3 && isBool(objectField(args[2], "ifNotExists"), true)):
					adds = ForeignKey;
				case "AddReferenceIfNotExists" if (args.length == 3 && RailsMigrationForeignKeyLedger.hasForeignKey(args[2])):
					adds = ForeignKey;
				case "AddCheckConstraint" if (args.length == 3 && isBool(objectField(args[2], "ifNotExists"), true)):
					adds = CheckConstraint;
				case _:
			}
			if (removes != null) {
				removed.push(removes + table);
				found = found.filter(addition -> addition.kind != removes || addition.table != table);
			}
			if (adds != null && !removed.contains(adds + table)) {
				found.push({
					kind: adds,
					operation: name,
					table: table,
					pos: operation.pos
				});
			}
		}
		return found;
	}

	static function report(addition:GuardedAddition):Void {
		var operation = addition.operation;
		var kind = addition.kind;
		var option = operation == "AddReferenceIfNotExists" ? "the existence check" : "ifNotExists";
		var removal = kind == ForeignKey ? "RemoveForeignKeyIfExists" : "RemoveCheckConstraintIfExists";
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_SQLITE_EXISTENCE_IGNORED)
			+
			'@:railsMigration $operation on "${addition.table}": Rails before 8.2 ignores $option on SQLite. If the table already has the $kind, it gets a second one, and Rails gives no error. Put Reversible([$removal(...)], []) before this operation. An app that never runs its migrations on SQLite can define ${RailsMigrationSqliteRebuilds.NO_SQLITE_DEFINE}.';
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, addition.pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", addition.pos);
		}
	}
}
#end

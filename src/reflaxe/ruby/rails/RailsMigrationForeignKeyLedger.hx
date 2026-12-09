package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/** One step of a migration that changes which foreign keys exist. **/
enum RailsForeignKeyEvent {
	/** The migration adds a foreign key. **/
	Add(key:RailsForeignKeyAddition);

	/** The migration removes foreign keys of `fromTable`; `toTable` is null when the operation does not name the target. **/
	Remove(fromTable:String, toTable:Null<String>);

	/** Raw SQL ran: the check no longer knows which foreign keys exist. **/
	Unknown;
}

/**
	A foreign key that a migration adds.

	`column` is null when the operation leaves the column to Rails
	(`AddForeignKey` without `column`). `toTable` is null when the operation
	leaves the table to Rails (`Reference` without `foreignKeyToTable`).
**/
typedef RailsForeignKeyAddition = {
	final fromTable:String;
	final column:Null<String>;
	final toTable:Null<String>;
	final pos:Position;
}

/** The foreign-key events of one migration, in operation order. **/
typedef RailsForeignKeyHistory = {
	final timestamp:String;
	final source:String;
	final events:Array<RailsForeignKeyEvent>;
}

private typedef LiveForeignKey = {
	final key:RailsForeignKeyAddition;
	final migration:RailsForeignKeyHistory;
}

/**
	Finds a foreign key that the migrations add twice.

	Why: Rails adds a second constraint without an error. `t.references
	..., foreign_key: true` in one migration and `add_foreign_key` on the same
	column in a later one leaves two foreign keys on the column, and
	`if_not_exists: true` does not help when the names differ, because Rails
	compares the name. The todoapp shipped that way (`add_foreign_key "todos",
	"users"` twice in `db/schema.rb`).

	What: `events` reads the typed `operations` literal of one migration and
	lists the foreign keys it adds and removes. `check` replays all migrations
	in timestamp order and reports each foreign key that is still present
	twice after the last one. A later migration that removes the keys and adds
	one back ends the report, which is the repair for a migration that has
	already run.

	The check prefers silence to a false report:

	- A removal clears every matching key. Rails on SQLite removes all
	  matches, and PostgreSQL removes one, so a third key can go unseen.
	- `ExecuteSql` clears everything: raw SQL can drop a constraint.
	- A `Reversible` contributes its `up` list only.
	- When an operation leaves the column to Rails, the column is the table
	  name without its final `s` plus `_id`. An irregular plural is not
	  matched.

	The report is a warning, because an existing application can hold such a
	pair in migrations that it cannot edit. `-D
	reflaxe_ruby_strict_duplicate_foreign_keys` makes it an error.
**/
class RailsMigrationForeignKeyLedger {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_duplicate_foreign_keys";

	/** Operations that remove foreign keys of the table in their first argument, or the table itself. **/
	static final TABLE_REMOVALS = [
		"RemoveForeignKeyByName",
		"RemoveForeignKeyByNameIfExists",
		"RemoveReference",
		"RemoveReferenceIfExists",
		"RemoveColumn",
		"RemoveColumnIfExists",
		"RemoveColumnWithType",
		"RemoveColumnWithDdl",
		"RemoveColumnIfExistsWithType",
		"RemoveColumnIfExistsWithDdl",
		"RemoveColumns",
		"RemoveColumnsWithType",
		"RenameColumn",
		"RenameColumnWithDdl",
		"RenameTable",
		"DropTable",
		"DropTableIfExists"
	];

	/** Lists the foreign-key events of an `Array<MigrationOperation>` literal. A value that is not a literal adds nothing. **/
	public static function events(operations:Null<TypedExpr>):Array<RailsForeignKeyEvent> {
		var out:Array<RailsForeignKeyEvent> = [];
		for (operation in arrayItems(operations)) {
			operationEvents(operation, out);
		}
		return out;
	}

	static function operationEvents(expr:TypedExpr, out:Array<RailsForeignKeyEvent>):Void {
		switch (unwrap(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				var table = args.length > 0 ? typedStringLiteral(args[0]) : null;
				switch (field.name) {
					case "Reversible" if (args.length == 2):
						for (operation in arrayItems(args[0])) {
							operationEvents(operation, out);
						}
					case "ExecuteSql":
						out.push(Unknown);
					case "CreateTable" if (args.length == 2 && table != null):
						referenceItems(table, objectField(args[1], "columns"), out);
					case "ChangeTable" if (args.length == 2 && table != null):
						changeTableEvents(table, args[1], out);
					case "AddReference" | "AddReferenceIfNotExists" if (args.length == 3 && table != null):
						referenceEvent(table, args[1], args[2], expr.pos, out);
					case "AddForeignKey" if (args.length == 3 && table != null):
						var toTable = typedStringLiteral(args[1]);
						if (toTable != null) {
							out.push(Add({
								fromTable: table,
								column: stringField(args[2], "column"),
								toTable: toTable,
								pos: expr.pos
							}));
						}
					case "RemoveForeignKey" | "RemoveForeignKeyIfExists" | "RemoveForeignKeyExactly" if (args.length >= 2 && table != null):
						out.push(Remove(table, typedStringLiteral(args[1])));
					case name if (table != null && TABLE_REMOVALS.indexOf(name) != -1):
						out.push(Remove(table, null));
					case _:
				}
			case _:
		}
	}

	/** A `ChangeTable` removes first when it has a removing or renaming member, then adds. **/
	static function changeTableEvents(table:String, options:TypedExpr, out:Array<RailsForeignKeyEvent>):Void {
		switch (unwrap(options).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					if (StringTools.startsWith(field.name, "remove") || StringTools.startsWith(field.name, "rename")) {
						out.push(Remove(table, null));
						break;
					}
				}
			case _:
		}
		referenceItems(table, objectField(options, "columns"), out);
		for (item in arrayItems(objectField(options, "foreignKeys"))) {
			var toTable = stringField(item, "toTable");
			var keyOptions = objectField(item, "options");
			if (toTable != null) {
				out.push(Add({
					fromTable: table,
					column: keyOptions == null ? null : stringField(keyOptions, "column"),
					toTable: toTable,
					pos: item.pos
				}));
			}
		}
	}

	static function referenceItems(table:String, columns:Null<TypedExpr>, out:Array<RailsForeignKeyEvent>):Void {
		for (item in arrayItems(columns)) {
			switch (unwrap(item).expr) {
				case TCall({expr: TField(_, FEnum(_, field))}, args) if (field.name == "Reference" && args.length == 2):
					referenceEvent(table, args[0], args[1], item.pos, out);
				case _:
			}
		}
	}

	/**
		Adds the foreign key of one reference, when it has one.

		The lowering emits `foreign_key:` for `foreignKey: true` and for every
		other `foreignKey*` option, except `foreignKeyValidate: true`, which is
		the Rails default and emits nothing.
	**/
	static function referenceEvent(table:String, nameExpr:TypedExpr, options:TypedExpr, pos:Position, out:Array<RailsForeignKeyEvent>):Void {
		var name = typedStringLiteral(nameExpr);
		if (name == null) {
			return;
		}
		var hasForeignKey = false;
		switch (unwrap(options).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					if (!StringTools.startsWith(field.name, "foreignKey")) {
						continue;
					}
					var isDefault = switch (unwrap(field.expr).expr) {
						case TConst(TBool(value)): field.name == "foreignKey" ? !value : value;
						case _: false;
					}
					hasForeignKey = hasForeignKey || !isDefault;
				}
			case _:
		}
		if (hasForeignKey) {
			out.push(Add({
				fromTable: table,
				column: name + "_id",
				toTable: stringField(options, "foreignKeyToTable"),
				pos: pos
			}));
		}
	}

	/**
		Replays `migrations` in timestamp order and reports every foreign key
		that is present twice after the last migration.

		Call it once, when every migration of the compilation is known: Reflaxe
		gives the classes in no fixed order, and a removal in a migration that
		arrives late must still count.
	**/
	public static function check(migrations:Array<RailsForeignKeyHistory>):Void {
		var ordered = migrations.copy();
		ordered.sort((a, b) -> a.timestamp < b.timestamp ? -1 : a.timestamp > b.timestamp ? 1 : 0);
		var live:Array<LiveForeignKey> = [];
		for (migration in ordered) {
			for (event in migration.events) {
				switch (event) {
					case Add(key):
						live.push({key: key, migration: migration});
					case Remove(fromTable, toTable):
						live = live.filter(entry -> entry.key.fromTable != fromTable
							|| (toTable != null && entry.key.toTable != null && entry.key.toTable != toTable));
					case Unknown:
						live = [];
				}
			}
		}
		for (index in 0...live.length) {
			var second = live[index];
			for (first in live.slice(0, index)) {
				if (sameForeignKey(first.key, second.key)) {
					report(first, second);
					break;
				}
			}
		}
	}

	static function sameForeignKey(a:RailsForeignKeyAddition, b:RailsForeignKeyAddition):Bool {
		if (a.fromTable != b.fromTable) {
			return false;
		}
		if (a.toTable != null && b.toTable != null && a.toTable != b.toTable) {
			return false;
		}
		if (a.column == null && b.column == null) {
			// Both leave the column to Rails, which derives the same one from the same table.
			return a.toTable != null && b.toTable != null;
		}
		var columnA = a.column ?? defaultColumn(a.toTable);
		var columnB = b.column ?? defaultColumn(b.toTable);
		return columnA != null && columnA == columnB;
	}

	/** The column that Rails derives from a regular plural table name, or null. **/
	static function defaultColumn(toTable:Null<String>):Null<String> {
		if (toTable == null || toTable.length < 2 || !StringTools.endsWith(toTable, "s")) {
			return null;
		}
		return toTable.substr(0, toTable.length - 1) + "_id";
	}

	static function report(first:LiveForeignKey, second:LiveForeignKey):Void {
		var key = second.key;
		var column = key.column ?? first.key.column;
		var toTable = key.toTable ?? first.key.toTable;
		var message = "@:railsMigration adds a second foreign key on "
			+ key.fromTable
			+ (column == null ? "" : "." + column)
			+ (toTable == null ? "" : " to " + toTable)
			+ ": "
			+ first.migration.source
			+ " ("
			+ first.migration.timestamp
			+ ") already adds one, and no migration removes it. Rails creates both constraints; ifNotExists does not prevent it when the names differ. "
			+ "If "
			+ second.migration.source
			+ " has not run anywhere, delete this foreign key or put RemoveForeignKey before it. "
			+ "If it has run, add a new migration that removes the foreign keys of the column and adds one back.";
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, key.pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", key.pos);
		}
	}

	static function arrayItems(expr:Null<TypedExpr>):Array<TypedExpr> {
		if (expr == null) {
			return [];
		}
		return switch (unwrap(expr).expr) {
			case TArrayDecl(values): values;
			case _: [];
		}
	}

	static function objectField(expr:TypedExpr, name:String):Null<TypedExpr> {
		switch (unwrap(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					if (field.name == name) {
						return field.expr;
					}
				}
			case _:
		}
		return null;
	}

	static function stringField(expr:TypedExpr, name:String):Null<String> {
		var value = objectField(expr, name);
		return value == null ? null : typedStringLiteral(value);
	}
}
#end

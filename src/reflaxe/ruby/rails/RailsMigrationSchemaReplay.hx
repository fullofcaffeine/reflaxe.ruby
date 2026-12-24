package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.naming.RubyNaming;

/** One migration as the checks that need the whole history see it. **/
typedef RailsMigrationHistoryEntry = {
	final timestamp:String;

	/** The full Haxe type name of the migration class. **/
	final source:String;

	/** The models whose tables the migration creates. **/
	final models:Array<ClassType>;

	/** The models that describe the schema of today. **/
	final knownModels:Array<ClassType>;

	final externalTables:Array<String>;

	/** The typed literal of the `operations` field, or null. **/
	final operations:Null<TypedExpr>;
}

/** The table of a model and the Rails type of each of its columns. **/
typedef RailsMigrationModelTypes = {
	final table:String;
	final types:Map<String, String>;
}

/** One column that a migration creates. The object stays the same when the column gets another name. **/
class RailsReplayedColumn {
	/** The Rails type, or null for a key that `Reference` creates. **/
	public final type:Null<String>;

	/** The words that tell the author where the type comes from. **/
	public final origin:String;

	public function new(type:Null<String>, origin:String) {
		this.type = type;
		this.origin = origin;
	}
}

/**
	Builds the schema that the Haxe migrations make, one migration at a time in
	timestamp order.

	Why: a check that knows only the models of today judges an old migration by
	columns that came later. This class knows the schema that a migration finds.

	What: `enter` starts a migration and creates the tables of its `models`;
	`applyAll` changes the schema as the operations do. Only the `up` list of a
	`Reversible` counts. A table or column that a Rails-owned Ruby migration
	creates is not here, and SQL text is not read. So an answer "the column
	exists" is reliable, and "it does not" is not.

	`RailsMigrationDefaultTypes` extends the replay for the column types, and
	`RailsMigrationNameHistory` uses it for the names.
**/
class RailsMigrationSchemaReplay {
	final modelTypes:ClassType->RailsMigrationModelTypes;
	final tables:Map<String, Map<String, RailsReplayedColumn>> = [];

	/** The migration that is replayed now. **/
	var migration:RailsMigrationHistoryEntry;

	public function new(modelTypes:ClassType->RailsMigrationModelTypes, first:RailsMigrationHistoryEntry) {
		this.modelTypes = modelTypes;
		this.migration = first;
	}

	/** The migrations in the order in which Rails runs them. **/
	public static function inOrder(migrations:Array<RailsMigrationHistoryEntry>):Array<RailsMigrationHistoryEntry> {
		var ordered = migrations.copy();
		ordered.sort((a, b) -> a.timestamp < b.timestamp ? -1 : a.timestamp > b.timestamp ? 1 : 0);
		return ordered;
	}

	/** Starts `next`: creates the tables of its `models`. **/
	public function enter(next:RailsMigrationHistoryEntry):Void {
		migration = next;
		for (model in next.models) {
			var created = modelTypes(model);
			var columns:Map<String, RailsReplayedColumn> = [];
			for (column => type in created.types) {
				columns.set(column, this.created(type));
			}
			tables.set(created.table, columns);
		}
	}

	/** Whether the schema has `table`, and in it `column` when that is not null. **/
	public function has(table:String, column:Null<String>):Bool {
		var columns = tables.get(table);
		return columns != null && (column == null || columns.exists(column));
	}

	public function applyAll(operations:Null<TypedExpr>):Void {
		for (operation in arrayItems(operations)) {
			var name = RailsMigrationDefaults.enumConstructor(operation);
			if (name != null) {
				apply(name, arguments(operation));
			}
		}
	}

	/** Changes the known schema as one operation does. An operation that is not in the list changes no table or column. **/
	function apply(name:String, args:Array<TypedExpr>):Void {
		switch (name) {
			// Only the `up` list describes the schema that the next migration finds.
			case "Reversible" if (args.length == 2):
				applyAll(args[0]);
			case "CreateTable" if (args.length == 2):
				var table = identifier(args[0]);
				tables.set(table, []);
				if (!isBool(objectField(args[1], "id"), false)) {
					columnsOf(table).set("id", created(null));
				}
				addItems(table, objectField(args[1], "columns"));
				if (isBool(objectField(args[1], "timestamps"), true)) {
					addTimestamps(table);
				}
			case "ChangeTable" if (args.length == 2):
				changeTable(identifier(args[0]), args[1]);
			case "AddColumn" | "AddColumnWithDdl" | "AddColumnIfNotExists" | "AddColumnIfNotExistsWithDdl" | "ChangeColumn" | "ChangeColumnWithDdl"
				if (args.length >= 3):
				setColumn(identifier(args[0]), identifier(args[1]), args[2]);
			case "AddReference" | "AddReferenceIfNotExists" if (args.length == 3):
				addReference(identifier(args[0]), identifier(args[1]), args[2]);
			case "RemoveReference" | "RemoveReferenceIfExists" if (args.length == 3):
				removeReference(identifier(args[0]), identifier(args[1]));
			case "AddTimestamps" | "AddTimestampsIfNotExists" if (args.length == 2):
				addTimestamps(identifier(args[0]));
			case "RemoveTimestamps" if (args.length == 2):
				removeTimestamps(identifier(args[0]));
			case "RemoveColumn" | "RemoveColumnIfExists" | "RemoveColumnWithType" | "RemoveColumnWithDdl" | "RemoveColumnIfExistsWithType" |
				"RemoveColumnIfExistsWithDdl" if (args.length >= 2):
				columnsOf(identifier(args[0])).remove(identifier(args[1]));
			case "RemoveColumns" | "RemoveColumnsWithType" if (args.length >= 2):
				for (column in arrayItems(args[1])) {
					columnsOf(identifier(args[0])).remove(identifier(column));
				}
			case "RenameColumn" | "RenameColumnWithDdl" if (args.length >= 3):
				renameColumn(identifier(args[0]), identifier(args[1]), identifier(args[2]));
			case "RenameTable" if (args.length == 2):
				var from = identifier(args[0]);
				tables.set(identifier(args[1]), columnsOf(from));
				tables.remove(from);
			case "DropTable" | "DropTableIfExists" if (args.length == 1):
				tables.remove(identifier(args[0]));
			case _:
		}
	}

	function changeTable(table:String, options:TypedExpr):Void {
		addItems(table, objectField(options, "columns"));
		for (item in arrayItems(objectField(options, "changeColumns"))) {
			setColumn(table, identifier(objectField(item, "name")), objectField(item, "column"));
		}
		changeTableDefaults(table, options);
		for (item in arrayItems(objectField(options, "renameColumns"))) {
			renameColumn(table, identifier(objectField(item, "from")), identifier(objectField(item, "to")));
		}
		for (item in arrayItems(objectField(options, "removeColumns"))) {
			for (column in arrayItems(objectField(item, "columns"))) {
				columnsOf(table).remove(identifier(column));
			}
		}
		for (item in arrayItems(objectField(options, "removeReferences"))) {
			removeReference(table, identifier(objectField(item, "name")));
		}
		if (objectField(options, "removeTimestamps") != null) {
			removeTimestamps(table);
		}
		if (objectField(options, "timestamps") != null) {
			addTimestamps(table);
		}
	}

	/** Called for a `ChangeTable` after its new columns and before its renames and removals. This class keeps no defaults. **/
	function changeTableDefaults(table:String, options:TypedExpr):Void {}

	function addItems(table:String, items:Null<TypedExpr>):Void {
		for (item in arrayItems(items)) {
			var args = arguments(item);
			switch (RailsMigrationDefaults.enumConstructor(item)) {
				case "Column" if (args.length == 2):
					setColumn(table, identifier(args[0]), args[1]);
				case "Reference" if (args.length == 2):
					addReference(table, identifier(args[0]), args[1]);
				case _:
			}
		}
	}

	function setColumn(table:String, column:String, definition:Null<TypedExpr>):Void {
		var constructor = definition == null ? null : RailsMigrationDefaults.enumConstructor(definition);
		var type = constructor == null ? null : RailsMigrationDefaults.columnType(constructor);
		if (type != null) {
			columnsOf(table).set(column, created(type));
		}
	}

	function addReference(table:String, name:String, options:TypedExpr):Void {
		columnsOf(table).set(name + "_id", created(null));
		if (isBool(objectField(options, "polymorphic"), true)) {
			columnsOf(table).set(name + "_type", created("string"));
		}
	}

	function removeReference(table:String, name:String):Void {
		columnsOf(table).remove(name + "_id");
		columnsOf(table).remove(name + "_type");
	}

	function addTimestamps(table:String):Void {
		for (column in ["created_at", "updated_at"]) {
			columnsOf(table).set(column, created("datetime"));
		}
	}

	function removeTimestamps(table:String):Void {
		columnsOf(table).remove("created_at");
		columnsOf(table).remove("updated_at");
	}

	function renameColumn(table:String, from:String, to:String):Void {
		var columns = columnsOf(table);
		var column = columns.get(from);
		columns.remove(from);
		if (column != null) {
			columns.set(to, column);
		}
	}

	function columnsOf(table:String):Map<String, RailsReplayedColumn> {
		var columns = tables.get(table);
		if (columns == null) {
			columns = [];
			tables.set(table, columns);
		}
		return columns;
	}

	function created(type:Null<String>):RailsReplayedColumn {
		return new RailsReplayedColumn(type, migration.source + " gives the column this type.");
	}

	/** The Rails name of a table or column literal; "" for a value that is not a literal, which is an error of its own. **/
	public static function identifier(expr:Null<TypedExpr>):String {
		var literal = expr == null ? null : typedStringLiteral(expr);
		return literal == null || literal == "" ? "" : RubyNaming.toMethodName(literal);
	}

	public static function isBool(expr:Null<TypedExpr>, value:Bool):Bool {
		return switch (expr == null ? null : unwrap(expr).expr) {
			case TConst(TBool(found)): found == value;
			case _: false;
		}
	}

	public static function arguments(expr:TypedExpr):Array<TypedExpr> {
		return switch (unwrap(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, _))}, args): args;
			case _: [];
		}
	}

	public static function arrayItems(expr:Null<TypedExpr>):Array<TypedExpr> {
		return switch (expr == null ? null : unwrap(expr).expr) {
			case TArrayDecl(values): values;
			case _: [];
		}
	}

	public static function objectField(expr:TypedExpr, name:String):Null<TypedExpr> {
		return switch (unwrap(expr).expr) {
			case TObjectDecl(fields): Lambda.find(fields, field -> field.name == name)?.expr;
			case _: null;
		}
	}
}
#end

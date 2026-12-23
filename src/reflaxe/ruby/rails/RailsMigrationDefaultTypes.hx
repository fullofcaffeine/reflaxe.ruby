package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.naming.RubyNaming;

/** One migration as `RailsMigrationDefaultTypes.check` sees it. **/
typedef RailsMigrationDefaultEntry = {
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

/** What the replay knows about one column. **/
private typedef ColumnFact = {
	final type:String;

	/** The words that tell the author where the type comes from. **/
	final origin:String;

	/** The report about the default that the column has now, or null. **/
	var problem:Null<DefaultProblem>;
}

private typedef DefaultProblem = {
	final code:String;
	final text:String;
	final pos:Position;

	/** True for `JsonDefault` and `SqlDefault`, which no released migration has: the report is an error. **/
	final isError:Bool;

	/** What to do with a migration that has run. **/
	final repair:String;
}

/**
	Finds a default that does not fit the type of its column in `ChangeDefault`
	and in the `ChangeTable` members `changeDefaults` and `changeNulls`.

	Why: these operations do not name the column type. Rails reads
	`StringDefault("CURRENT_TIMESTAMP")` on a date column as a value, finds no
	date, and removes the default without a message. It stores
	`StringDefault("{}")` on a JSON column as the JSON string `"{}"`.

	What: `check` replays the operations of all migrations in timestamp order
	and keeps the type of each column that a Haxe migration creates. A column
	that no Haxe migration creates has the type of the `knownModels` entry. That
	is the type of today, and an old migration can be older than the type.

	The report about `StringDefault` is a warning, because these migrations
	compiled and can have run.
	`-D reflaxe_ruby_strict_migration_defaults` makes it an error. A later
	migration that sets a right default for the column ends the report, so an
	author can repair a schema without a change to an old migration.
	`externalTables` ends it for a table that Rails owns.

	A default that only a rollback sets (`from`, and the `down` list of a
	`Reversible`) is not checked: it restores what the column had.
**/
class RailsMigrationDefaultTypes {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_migration_defaults";

	static inline final REPAIR_DEFAULT = "set the right default in a new migration";
	static inline final REPAIR_ROWS = "repair the rows in a new migration; the table in externalTables of this migration then ends the report";

	/** The operations and the `ChangeTable` members that set a default or write one to the rows. **/
	static final DEFAULT_CHANGES = ["ChangeDefault", "ChangeNullWithDefault", "changeDefaults", "changeNulls"];

	final modelTypes:ClassType->RailsMigrationModelTypes;
	final tables:Map<String, Map<String, ColumnFact>> = [];

	/** Reports that no later default can end. **/
	final problems:Array<DefaultProblem> = [];

	/** The migration that is replayed now. **/
	var migration:RailsMigrationDefaultEntry;

	function new(modelTypes:ClassType->RailsMigrationModelTypes, first:RailsMigrationDefaultEntry) {
		this.modelTypes = modelTypes;
		this.migration = first;
	}

	/** Call it once, when every migration of the compilation is known. `modelTypes` is called only when a migration changes a default. **/
	public static function check(migrations:Array<RailsMigrationDefaultEntry>, modelTypes:ClassType->RailsMigrationModelTypes):Void {
		if (!Lambda.exists(migrations, migration -> changesDefault(migration.operations))) {
			return;
		}
		var ordered = migrations.copy();
		ordered.sort((a, b) -> a.timestamp < b.timestamp ? -1 : a.timestamp > b.timestamp ? 1 : 0);
		var replay = new RailsMigrationDefaultTypes(modelTypes, ordered[0]);
		for (migration in ordered) {
			replay.migration = migration;
			for (model in migration.models) {
				var created = modelTypes(model);
				var columns:Map<String, ColumnFact> = [];
				for (column => type in created.types) {
					columns.set(column, replay.created(type));
				}
				replay.tables.set(created.table, columns);
			}
			replay.applyAll(migration.operations);
		}
		replay.report();
	}

	static function changesDefault(operations:Null<TypedExpr>):Bool {
		return Lambda.exists(arrayItems(operations), operation -> {
			var name = RailsMigrationDefaults.enumConstructor(operation);
			var args = arguments(operation);
			DEFAULT_CHANGES.contains(name)
			|| (name == "Reversible" && args.length == 2 && changesDefault(args[0]))
			|| (name == "ChangeTable"
				&& args.length == 2
				&& Lambda.exists(DEFAULT_CHANGES, member -> objectField(args[1], member) != null));
		});
	}

	function applyAll(operations:Null<TypedExpr>):Void {
		for (operation in arrayItems(operations)) {
			var name = RailsMigrationDefaults.enumConstructor(operation);
			if (name != null) {
				apply(name, arguments(operation));
			}
		}
	}

	/** Changes the known schema as one operation does. An operation that is not in the list changes no column type. **/
	function apply(name:String, args:Array<TypedExpr>):Void {
		switch (name) {
			// Only the `up` list describes the schema that the next migration finds.
			case "Reversible" if (args.length == 2):
				applyAll(args[0]);
			case "CreateTable" if (args.length == 2):
				var table = identifier(args[0]);
				tables.set(table, []);
				addItems(table, objectField(args[1], "columns"));
				if (isTrue(objectField(args[1], "timestamps"))) {
					addTimestamps(table);
				}
			case "ChangeTable" if (args.length == 2):
				changeTable(identifier(args[0]), args[1]);
			case "AddColumn" | "AddColumnWithDdl" | "AddColumnIfNotExists" | "AddColumnIfNotExistsWithDdl" | "ChangeColumn" | "ChangeColumnWithDdl"
				if (args.length >= 3):
				setColumn(identifier(args[0]), identifier(args[1]), args[2]);
			case "AddTimestamps" | "AddTimestampsIfNotExists" if (args.length == 2):
				addTimestamps(identifier(args[0]));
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
			case "ExecuteSql":
				// The SQL can change any column.
				for (table in [for (table in tables.keys()) table]) {
					tables.remove(table);
				}
			case "ChangeDefault" if (args.length == 4):
				changeDefault("ChangeDefault", identifier(args[0]), identifier(args[1]), args[3]);
			case "ChangeNullWithDefault" if (args.length == 4):
				checkRowValue("ChangeNullWithDefault", identifier(args[0]), identifier(args[1]), args[3]);
			case _:
		}
	}

	function changeTable(table:String, options:TypedExpr):Void {
		addItems(table, objectField(options, "columns"));
		for (item in arrayItems(objectField(options, "changeColumns"))) {
			setColumn(table, identifier(objectField(item, "name")), objectField(item, "column"));
		}
		for (item in arrayItems(objectField(options, "changeDefaults"))) {
			changeDefault("ChangeTable changeDefaults", table, identifier(objectField(item, "name")), objectField(item, "to"));
		}
		for (item in arrayItems(objectField(options, "changeNulls"))) {
			checkRowValue("ChangeTable changeNulls", table, identifier(objectField(item, "name")), objectField(item, "defaultValue"));
		}
		for (item in arrayItems(objectField(options, "renameColumns"))) {
			renameColumn(table, identifier(objectField(item, "from")), identifier(objectField(item, "to")));
		}
		for (item in arrayItems(objectField(options, "removeColumns"))) {
			for (column in arrayItems(objectField(item, "columns"))) {
				columnsOf(table).remove(identifier(column));
			}
		}
		if (objectField(options, "timestamps") != null) {
			addTimestamps(table);
		}
	}

	function addItems(table:String, items:Null<TypedExpr>):Void {
		for (item in arrayItems(items)) {
			var args = arguments(item);
			if (RailsMigrationDefaults.enumConstructor(item) == "Column" && args.length == 2) {
				setColumn(table, identifier(args[0]), args[1]);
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

	function addTimestamps(table:String):Void {
		for (column in ["created_at", "updated_at"]) {
			columnsOf(table).set(column, created("datetime"));
		}
	}

	function renameColumn(table:String, from:String, to:String):Void {
		var columns = columnsOf(table);
		var fact = columns.get(from);
		columns.remove(from);
		if (fact != null) {
			columns.set(to, fact);
		}
	}

	function columnsOf(table:String):Map<String, ColumnFact> {
		var columns = tables.get(table);
		if (columns == null) {
			columns = [];
			tables.set(table, columns);
		}
		return columns;
	}

	function created(type:String):ColumnFact {
		return {type: type, origin: migration.source + " gives the column this type.", problem: null};
	}

	/** The column in the replayed schema, else in a known model; null for an unknown column and for an external table. **/
	function factOf(table:String, column:String):Null<ColumnFact> {
		if (migration.externalTables.contains(table)) {
			return null;
		}
		var known = columnsOf(table).get(column);
		if (known != null) {
			return known;
		}
		for (model in migration.knownModels) {
			var current = modelTypes(model);
			var type = current.table == table ? current.types.get(column) : null;
			if (type != null) {
				var fact:ColumnFact = {
					type: type,
					origin: "The model " + model.name +
					" gives the column this type today. If it had another type when this migration ran, list the table in externalTables of the migration.",
					problem: null
				};
				columnsOf(table).set(column, fact);
				return fact;
			}
		}
		return null;
	}

	/** Checks the default that `operation` sets. It replaces an earlier default of the column, and so its report. **/
	function changeDefault(operation:String, table:String, column:String, value:Null<TypedExpr>):Void {
		var fact = value == null ? null : factOf(table, column);
		if (fact == null) {
			return;
		}
		fact.problem = null;
		var name = RailsMigrationDefaults.enumConstructor(value);
		var args = arguments(value);
		var text = args.length == 1 ? typedStringLiteral(args[0]) : null;
		var place = "@:railsMigration " + operation + " of the " + fact.type + " column " + table + "." + column;
		switch (name) {
			case "StringDefault" if (text != null && isDateType(fact.type) && !RailsMigrationSafety.isDateValue(text)):
				fact.problem = {
					code: RailsDiagnosticCodes.MIGRATION_DATE_DEFAULT_INVALID,
					text: '$place gives StringDefault("$text"), which is not a ${fact.type} value. Rails does not run it as SQL: the column gets no default, and Rails reports nothing. ${RailsDiagnosticText.migrationSqlDefault(fact.type, "SqlDefault(CurrentTimestamp)", "SqlDefault(CurrentDate)")} ${fact.origin}',
					pos: value.pos,
					isError: false,
					repair: REPAIR_DEFAULT
				};
			case "StringDefault" if (text != null && isJsonType(fact.type) && RailsMigrationSafety.isJsonObjectOrArray(text)):
				fact.problem = mismatch('$place gives StringDefault(...) with the text of a JSON object or array. Rails stores it as a JSON string, not as that value. Write JsonDefault(...) with the same text. ${fact.origin}',
					value.pos, false);
			case "JsonDefault" if (!isJsonType(fact.type)):
				problems.push(mismatch('$place gives JsonDefault, which only a json or jsonb column can take: Rails raises TypeError or stores other text. Write StringDefault, IntDefault, FloatDefault, or BoolDefault. ${fact.origin}',
					value.pos, true));
			case "SqlDefault" if (!["date", "datetime", "timestamp", "timestamptz", "string", "text"].contains(fact.type)):
				problems.push(mismatch('$place gives SqlDefault, which is a date or a time stamp and not a ${fact.type}. Write a value of the column type, or use ExecuteSql(up, down) for another SQL expression. ${fact.origin}',
					value.pos, true));
			case _:
		}
	}

	/** Checks the value that `operation` writes to the rows that have none. **/
	function checkRowValue(operation:String, table:String, column:String, value:Null<TypedExpr>):Void {
		var fact = value == null ? null : factOf(table, column);
		var args = value == null ? [] : arguments(value);
		var text = args.length == 1 ? typedStringLiteral(args[0]) : null;
		if (fact != null && text != null && isDateType(fact.type) && !RailsMigrationSafety.isDateValue(text)) {
			problems.push({
				code: RailsDiagnosticCodes.MIGRATION_DATE_DEFAULT_INVALID,
				text: '@:railsMigration $operation of the ${fact.type} column $table.$column gives StringDefault("$text"), which is not a ${fact.type} value. Rails does not run it as SQL: it writes the text itself to the rows, or the migration fails. Write a value such as StringDefault("2026-01-31"), or fill the rows with DataMigration(up, down) first. ${fact.origin}',
				pos: value.pos,
				isError: false,
				repair: REPAIR_ROWS
			});
		}
	}

	static function mismatch(text:String, pos:Position, isError:Bool):DefaultProblem {
		return {
			code: RailsDiagnosticCodes.MIGRATION_DEFAULT_MISMATCH,
			text: text,
			pos: pos,
			isError: isError,
			repair: REPAIR_DEFAULT
		};
	}

	static function isDateType(type:String):Bool {
		return ["date", "datetime", "timestamp", "timestamptz", "time"].contains(type);
	}

	static function isJsonType(type:String):Bool {
		return type == "json" || type == "jsonb";
	}

	function report():Void {
		for (columns in tables) {
			for (fact in columns) {
				if (fact.problem != null) {
					problems.push(fact.problem);
				}
			}
		}
		// A map has no fixed order: sort, so that each compile prints the same list.
		var ordered = [for (problem in problems) {key: positionKey(problem.pos), problem: problem}];
		ordered.sort((a, b) -> a.key < b.key ? -1 : a.key > b.key ? 1 : 0);
		for (entry in ordered) {
			var message = RailsDiagnosticCodes.tag(entry.problem.code) + entry.problem.text;
			if (entry.problem.isError || Context.defined(STRICT_DEFINE)) {
				Context.error(message, entry.problem.pos);
			} else {
				Context.warning(message
					+ " If this migration has run, keep it and set the right default in a new migration. Define "
					+ STRICT_DEFINE
					+ " to make this an error.",
					entry.problem.pos);
			}
		}
	}

	static function positionKey(pos:Position):String {
		var info = Context.getPosInfos(pos);
		return info.file + ":" + StringTools.lpad(Std.string(info.min), "0", 10);
	}

	/** The Rails name of a table or column literal; "" for a value that is not a literal, which is an error of its own. **/
	static function identifier(expr:Null<TypedExpr>):String {
		var literal = expr == null ? null : typedStringLiteral(expr);
		return literal == null || literal == "" ? "" : RubyNaming.toMethodName(literal);
	}

	static function isTrue(expr:Null<TypedExpr>):Bool {
		return expr != null && unwrap(expr).expr.match(TConst(TBool(true)));
	}

	static function arguments(expr:TypedExpr):Array<TypedExpr> {
		return switch (unwrap(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, _))}, args): args;
			case _: [];
		}
	}

	static function arrayItems(expr:Null<TypedExpr>):Array<TypedExpr> {
		return switch (expr == null ? null : unwrap(expr).expr) {
			case TArrayDecl(values): values;
			case _: [];
		}
	}

	static function objectField(expr:TypedExpr, name:String):Null<TypedExpr> {
		return switch (unwrap(expr).expr) {
			case TObjectDecl(fields): Lambda.find(fields, field -> field.name == name)?.expr;
			case _: null;
		}
	}
}
#end

package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay;
import reflaxe.ruby.rails.RailsMigrationsCompiler.RailsMigrationModelMetadata;

/** What later migrations add to a table that a migration creates from its model. The values are the class names of these migrations. **/
typedef RailsLaterAdditions = {
	final columns:Map<String, String>;

	/** The columns with an ordinary index of their own that a later migration adds. **/
	final indexes:Map<String, String>;
}

/** A table that `models: [...]` creates, during the replay. **/
private typedef ModelTable = {
	/** The table name in the migration that creates it. **/
	final name:String;

	/** The full Haxe type name of that migration. **/
	final source:String;

	/** The columns of the model, as the migration would create them. **/
	final original:Map<String, RailsReplayedColumn>;

	final indexed:Map<String, Bool>;
	final later:RailsLaterAdditions;
}

/** A column that a migration removes or renames, and that the new table never had. **/
private typedef MissingColumn = {
	final table:ModelTable;
	final column:String;
	final operation:String;
	final migration:String;
	final pos:Position;
}

/**
	The tables that `@:railsMigration({models: [...]})` creates from the models of
	today.

	Why: the model changes and the migration does not. When a developer adds
	`status` to `Todo` and writes `AddColumn("todos", "status", ...)`, the create
	migration gets the column too. Rails does not run that migration again in an
	existing database. A new database runs both, and the second one fails with
	"duplicate column name".

	What: `laterAdditions` replays the Haxe migrations and finds the columns and
	indexes of such a table that a later migration adds. The create migration
	leaves them out, so its Ruby stays what it was when it ran, and a comment in it
	names the later migration. A new database could not run the old text, so no
	database can depend on it. An operation with `IfNotExists` accepts the column
	that is already there, so it changes nothing.

	`check` warns about what the compiler cannot repair:

	- a later migration removes or renames a column that the model of today does
	  not have, so a new database never gets it (`RHX2061`);
	- a column has `unique: true` without `index: true`, and no migration adds a
	  unique index, so the database accepts duplicates (`RHX2060`).

	Limits: a Rails-owned Ruby migration is not seen. SQL text is not read, so a
	column that an earlier `ExecuteSql` names is left as it is.
**/
class RailsMigrationModelTables {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_migration_models";

	final metadata:RailsMigrationModelMetadata;
	final modelTypes:ClassType->RailsMigrationModelTypes;
	var replay:Null<ModelTableReplay> = null;

	public function new(metadata:RailsMigrationModelMetadata, modelTypes:ClassType->RailsMigrationModelTypes) {
		this.metadata = metadata;
		this.modelTypes = modelTypes;
	}

	/** Forgets the migrations of the previous compilation. **/
	public function reset():Void {
		replay = null;
	}

	/** What later migrations add to the table of `model`, when the migration `source` creates it. **/
	public function laterAdditions(source:String, model:ClassType):RailsLaterAdditions {
		var name = metadata.tableName(model);
		var table = Lambda.find(replayed().modelTables, table -> table.name == name && table.source == source);
		return table == null ? {columns: [], indexes: []} : table.later;
	}

	/** The comments above the `create_table` block. A migration that has run has another text now, so the file says why. **/
	public static function comments(later:RailsLaterAdditions):Array<String> {
		var out:Array<String> = [];
		for (what => names in ["" => later.columns, "the index on " => later.indexes]) {
			var sorted = [for (column in names.keys()) column];
			sorted.sort(Reflect.compare);
			for (column in sorted) {
				out.push('# ${names.get(column)} adds $what$column later.');
			}
		}
		out.sort(Reflect.compare);
		return out;
	}

	/** The timestamp columns of a `create_table` block, without those that a later migration adds. **/
	public static function timestampLines(later:RailsLaterAdditions):Array<String> {
		var columns = ["created_at", "updated_at"].filter(column -> !later.columns.exists(column));
		return columns.length == 2 ? ["t.timestamps"] : [for (column in columns) 't.datetime :$column, null: false'];
	}

	/** Reports the faults of the tables. Call it once, when every migration of the compilation is known. **/
	public function check(migrations:Array<RailsMigrationHistoryEntry>):Void {
		if (!Lambda.exists(migrations, migration -> migration.models.length > 0)) {
			return;
		}
		for (missing in replayed().missing) {
			reportMissing(missing);
		}
		for (migration in migrations) {
			for (model in migration.models) {
				checkUniqueColumns(migration, model);
			}
		}
	}

	function replayed():ModelTableReplay {
		if (replay == null) {
			var migrations = RailsMigrationSchemaReplay.inOrder(history());
			replay = new ModelTableReplay(modelTypes, indexedColumns, migrations[0]);
			for (migration in migrations) {
				replay.enter(migration);
				replay.applyAll(migration.operations);
			}
		}
		return replay;
	}

	/**
		Every migration class of the compilation. The create migration can be
		written before the later one is compiled, so this reads the classes and not
		the registry of `RailsMigrationsCompiler`. Wrong options are reported there.
	**/
	static function history():Array<RailsMigrationHistoryEntry> {
		var out:Array<RailsMigrationHistoryEntry> = [];
		for (moduleType in Context.getAllModuleTypes()) {
			switch (moduleType) {
				case TClassDecl(RubyTypeSnapshots.classOf(_) => migration) if (migration.meta.has(":railsMigration")):
					var options = migration.meta.extract(":railsMigration")[0].params;
					if (options == null || options.length == 0) {
						continue;
					}
					var timestamp = text(option(options[0], "timestamp"));
					var operations = Lambda.find(migration.statics.get(), field -> field.name == "operations");
					if (timestamp != null) {
						out.push({
							timestamp: timestamp,
							source: migration.pack.concat([migration.name]).join("."),
							models: models(option(options[0], "models")),
							knownModels: models(option(options[0], "knownModels")),
							externalTables: [],
							operations: operations == null ? null : operations.expr()
						});
					}
				case _:
			}
		}
		return out;
	}

	static function models(names:Null<Expr>):Array<ClassType> {
		return switch (names == null ? null : names.expr) {
			case EArrayDecl(values): [
					for (value in values) {
						var name = text(value);
						var type = name == null ? null : RailsMigrationModelLoading.find(name);
						switch (type == null ? null : Context.follow(type)) {
							case TInst(RubyTypeSnapshots.classOf(_) => model, _) if (model.meta.has(":railsModel")):
								model;
							case _:
								continue;
						}
					}
				];
			case _: [];
		}
	}

	function indexedColumns(model:ClassType):Map<String, Bool> {
		return [
			for (field in model.fields.get())
				if (field.meta.has(":railsColumn")) {
					var info = metadata.columnInfo(field);
					info.rubyName => info.index
					&& !info.primaryKey;
				}];
	}

	function checkUniqueColumns(migration:RailsMigrationHistoryEntry, model:ClassType):Void {
		var table = metadata.tableName(model);
		for (field in model.fields.get()) {
			if (!field.meta.has(":railsColumn")) {
				continue;
			}
			var info = metadata.columnInfo(field);
			var addedBy = laterAdditions(migration.source, model).columns.get(info.rubyName);
			var writesIndex = info.index && addedBy == null;
			if (!info.unique || writesIndex || info.primaryKey || replayed().hasUniqueIndex(table, info.rubyName)) {
				continue;
			}
			var options = field.meta.extract(":railsColumn")[0].params;
			var unique = options == null || options.length == 0 ? null : option(options[0], "unique");
			var addIndex = 'AddIndex("$table", "${info.rubyName}", {unique: true})';
			var fix = addedBy == null ? '${migration.source} writes an index only for index: true. If ${migration.source} has not run yet, write @:railsColumn({index: true, unique: true}). If it has run, add a migration with $addIndex, and first remove the rows with equal values.' : '$addedBy adds the column without one. Add a migration with $addIndex, and first remove the rows with equal values.';
			report(RailsDiagnosticCodes.MIGRATION_UNIQUE_WITHOUT_INDEX,
				'@:railsColumn({unique: true}) of ${model.name}.${field.name} makes no unique index, so the database accepts two rows with the same value: $fix',
				unique == null ? field.pos : unique.pos);
		}
	}

	static function reportMissing(missing:MissingColumn):Void {
		var name = missing.table.name + "." + missing.column;
		var removes = missing.operation.toLowerCase().indexOf("remove") != -1;
		var fix = removes ? "Write " + ifExists(missing.operation) + ", which does nothing in a new database, or replace" : "Replace";
		report(RailsDiagnosticCodes.MIGRATION_MODEL_COLUMN_MISSING,
			'@:railsMigration ${missing.operation} of $name in ${missing.migration} fails in a new database. ${missing.table.source} creates "${missing.table.name}" with models, so from the model of today, which has no ${missing.column}. $fix models in ${missing.table.source} with CreateTable and the columns that the table had when that migration ran.',
			missing.pos);
	}

	/** The form of a removal that accepts a missing column. **/
	static function ifExists(operation:String):String {
		return switch (operation) {
			case "RemoveColumns" | "RemoveColumnsWithType" | "ChangeTable removeColumns": "RemoveColumnIfExists for each column";
			case "RemoveReference" | "ChangeTable removeReferences": "RemoveReferenceIfExists";
			case _: StringTools.replace(operation, "RemoveColumn", "RemoveColumnIfExists");
		}
	}

	static function report(code:String, text:String, pos:Position):Void {
		var message = RailsDiagnosticCodes.tag(code) + text;
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", pos);
		}
	}

	static function option(options:Expr, name:String):Null<Expr> {
		return switch (options.expr) {
			case EObjectDecl(fields): Lambda.find(fields, field -> field.field == name)?.expr;
			case _: null;
		}
	}

	static function text(value:Null<Expr>):Null<String> {
		return switch (value == null ? null : value.expr) {
			case EConst(CString(text, _)): text;
			case _: null;
		}
	}
}

/** Replays the migrations and remembers what they do to the tables of `models`. **/
private class ModelTableReplay extends RailsMigrationSchemaReplay {
	public final modelTables:Array<ModelTable> = [];
	public final missing:Array<MissingColumn> = [];

	final indexedColumns:ClassType->Map<String, Bool>;

	/** `table.column` of each unique index on one column. **/
	final uniqueIndexes:Map<String, Bool> = [];

	/** The SQL texts so far. Null is a text that is not a literal. **/
	final sql:Array<Null<String>> = [];

	public function new(modelTypes:ClassType->RailsMigrationModelTypes, indexedColumns:ClassType->Map<String, Bool>, first:RailsMigrationHistoryEntry) {
		super(modelTypes, first);
		this.indexedColumns = indexedColumns;
	}

	/** Raw SQL that names the column can make the index, so the answer is then yes. **/
	public function hasUniqueIndex(table:String, column:String):Bool {
		return sqlNames(column) || uniqueIndexes.exists(table + "." + column);
	}

	/** Whether raw SQL can have made or removed `column`. **/
	function sqlNames(column:String):Bool {
		return Lambda.exists(sql, text -> text == null || text.indexOf(column) != -1);
	}

	override public function enter(next:RailsMigrationHistoryEntry):Void {
		super.enter(next);
		for (model in next.models) {
			var name = modelTypes(model).table;
			modelTables.push({
				name: name,
				source: next.source,
				original: columnsOf(name).copy(),
				indexed: indexedColumns(model),
				later: {columns: [], indexes: []}
			});
		}
	}

	override function apply(name:String, args:Array<TypedExpr>):Void {
		var table = args.length == 0 ? "" : identifier(args[0]);
		switch (name) {
			case "ExecuteSql" | "DataMigration" if (args.length == 2):
				sql.push(typedStringLiteral(args[0]));
			case "CreateTable" if (args.length == 2):
				readItems(table, objectField(args[1], "columns"));
			case "AddColumn" | "AddColumnWithDdl" if (args.length >= 3):
				added(table, identifier(args[1]));
			case "AddReference" if (args.length == 3):
				referenceAdded(table, args[1], args[2]);
			case "AddTimestamps" if (args.length == 2):
				timestampsAdded(table);
			case "AddIndex" if (args.length == 3):
				indexAdded(table, identifier(args[1]), args[2]);
			case "AddCompositeIndex" if (args.length == 3):
				indexesAdded(table, args[1], args[2]);
			case "AddUniqueConstraint" | "AddUniqueConstraintIfNotExists" if (args.length == 3):
				uniqueColumns(table, args[1]);
			case "RemoveColumn" | "RemoveColumnWithType" | "RemoveColumnWithDdl" | "RenameColumn" | "RenameColumnWithDdl" if (args.length >= 2):
				needed(table, args[1], name);
			case "RemoveColumns" | "RemoveColumnsWithType" if (args.length >= 2):
				for (column in RailsMigrationSchemaReplay.arrayItems(args[1])) {
					needed(table, column, name);
				}
			case "RemoveReference" if (args.length == 3):
				needed(table, args[1], name, "_id");
			case "ChangeTable" if (args.length == 2):
				readItems(table, objectField(args[1], "columns"));
				if (objectField(args[1], "timestamps") != null) {
					timestampsAdded(table);
				}
				for (item in items(args[1], "removeColumns")) {
					for (column in RailsMigrationSchemaReplay.arrayItems(objectField(item, "columns"))) {
						needed(table, column, "ChangeTable removeColumns");
					}
				}
				for (item in items(args[1], "renameColumns")) {
					needed(table, objectField(item, "from"), "ChangeTable renameColumns");
				}
				for (item in items(args[1], "removeReferences")) {
					needed(table, objectField(item, "name"), "ChangeTable removeReferences", "_id");
				}
			case _:
		}
		super.apply(name, args);
	}

	function readItems(table:String, items:Null<TypedExpr>):Void {
		for (item in RailsMigrationSchemaReplay.arrayItems(items)) {
			var args = RailsMigrationSchemaReplay.arguments(item);
			switch (RailsMigrationDefaults.enumConstructor(item)) {
				case "Column" if (args.length == 2):
					added(table, identifier(args[0]));
				case "Reference" if (args.length == 2):
					referenceAdded(table, args[0], args[1]);
				case "Index" if (args.length == 2):
					indexesAdded(table, args[0], args[1]);
				case _:
			}
		}
	}

	/** The table that a migration before this one creates from a model, or null. A renamed table keeps its columns object. **/
	function modelTable(table:String):Null<ModelTable> {
		var columns = tables.get(table);
		return columns == null ? null : Lambda.find(modelTables, made -> made.source != migration.source && holdsColumnsOf(made, columns));
	}

	static function holdsColumnsOf(made:ModelTable, columns:Map<String, RailsReplayedColumn>):Bool {
		return Lambda.exists(made.original, column -> Lambda.has(columns, column));
	}

	/** An operation that adds a column fails when the create migration already made it. **/
	function added(table:String, column:String):Void {
		var made = modelTable(table);
		if (made != null) {
			var present = columnsOf(table).get(column);
			if (present != null && made.original.get(column) == present && !sqlNames(column)) {
				made.later.columns.set(column, className());
			}
		}
	}

	function referenceAdded(table:String, name:TypedExpr, options:TypedExpr):Void {
		var reference = identifier(name);
		added(table, reference + "_id");
		if (isTrue(objectField(options, "polymorphic"))) {
			added(table, reference + "_type");
		}
		if (isTrue(objectField(options, "indexUnique"))) {
			uniqueIndexes.set(table + "." + reference + "_id", true);
		}
	}

	function timestampsAdded(table:String):Void {
		added(table, "created_at");
		added(table, "updated_at");
	}

	function indexesAdded(table:String, columns:TypedExpr, options:TypedExpr):Void {
		switch (RailsMigrationSchemaReplay.arrayItems(columns)) {
			case [column]:
				indexAdded(table, identifier(column), options);
			case _:
		}
	}

	/** Two indexes with the derived name conflict. An index with another name is a second index. **/
	function indexAdded(table:String, column:String, options:TypedExpr):Void {
		if (isTrue(objectField(options, "unique"))) {
			uniqueIndexes.set(table + "." + column, true);
		}
		var made = modelTable(table);
		if (made != null
			&& made.indexed.get(column) == true
			&& made.original.get(column) == columnsOf(table).get(column)
			&& objectField(options, "name") == null
			&& !isTrue(objectField(options, "ifNotExists"))) {
			made.later.indexes.set(column, className());
		}
	}

	function uniqueColumns(table:String, columns:TypedExpr):Void {
		switch (RailsMigrationSchemaReplay.arrayItems(columns)) {
			case [column]:
				uniqueIndexes.set(table + "." + identifier(column), true);
			case _:
		}
	}

	/**
		An operation that needs a column fails when no migration made it. A migration
		with known models has the error of `RailsMigrationNameHistory` for the name.
	**/
	function needed(table:String, name:Null<TypedExpr>, operation:String, suffix:String = ""):Void {
		if (name == null || migration.knownModels.length + migration.models.length > 0) {
			return;
		}
		var column = identifier(name) + suffix;
		var made = modelTable(table);
		if (made != null && !has(table, column) && !sqlNames(column)) {
			missing.push({
				table: made,
				column: column,
				operation: operation,
				migration: migration.source,
				pos: name.pos
			});
		}
	}

	function className():String {
		return migration.source.split(".").pop();
	}

	static function items(options:TypedExpr, name:String):Array<TypedExpr> {
		return RailsMigrationSchemaReplay.arrayItems(objectField(options, name));
	}

	static function identifier(expr:Null<TypedExpr>):String {
		return RailsMigrationSchemaReplay.identifier(expr);
	}

	static function objectField(expr:TypedExpr, name:String):Null<TypedExpr> {
		return RailsMigrationSchemaReplay.objectField(expr, name);
	}

	static function isTrue(expr:Null<TypedExpr>):Bool {
		return RailsMigrationSchemaReplay.isBool(expr, true);
	}
}
#end

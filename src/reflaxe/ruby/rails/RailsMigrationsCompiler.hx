package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubyFloatLiteral.rubyFloatLiteral;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metadataStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsMigrationForeignKeyLedger.RailsForeignKeyEvent;
import reflaxe.ruby.rails.RailsMigrationModelKeys.RailsModelKey;
import reflaxe.ruby.rails.RailsMigrationModelKeys.RailsModelKeyLines;
import reflaxe.ruby.rails.RailsMigrationModelTables.RailsLaterAdditions;
import reflaxe.ruby.rails.RailsMigrationNameHistory.RailsMigrationUnknownName;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.RailsMigrationHistoryEntry;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.RailsMigrationModelTypes;
import reflaxe.ruby.rails.RailsMigrationSyntax.RailsMigrationForeignKeyRef;
import reflaxe.ruby.rails.RailsMigrationSyntax.RailsMigrationOperationInfo;
import reflaxe.ruby.rails.RailsMigrationTableNames.RailsMigrationTableNameFacts;

/**
	Model facts the migration compiler reads but does not own.

	Table naming and `@:railsColumn` parsing belong to the ActiveRecord model
	surface, which still lives in the compiler root. The root passes those two
	functions in, so this module needs no dependency back on `RubyCompiler`.
**/
typedef RailsMigrationModelMetadata = {
	/** Rails table name of a `@:railsModel` class. **/
	final tableName:ClassType->Null<String>;

	/** Parsed `@:railsColumn` options of one model field. **/
	final columnInfo:ClassField->RailsColumnInfo;
}

/** A model path written in `@:railsMigration`, and its place in the file. **/
typedef RailsMigrationModelName = {
	final path:String;
	final pos:Position;
}

/** One validated migration file: its `db/migrate` path, Ruby text, and source type. **/
typedef RailsMigrationArtifactPlan = {
	final outputPath:String;
	final body:String;
	final source:String;
}

/** The parsed `@:railsMigration(...)` options plus the lowered operations. **/
typedef RailsMigrationConfig = {
	/** The full Haxe type name of the migration class. **/
	source:String,

	timestamp:String,
	className:String,
	version:String,
	disableDdlTransaction:Bool,
	models:Array<ClassType>,
	knownModels:Array<ClassType>,
	externalTables:Array<String>,
	operations:Array<RailsMigrationOperationInfo>,

	/** The names that wait for `RailsMigrationNameHistory`. **/
	unknownNames:Array<RailsMigrationUnknownName>
}

/**
	Tables and columns known while one migration's operations are checked.

	`columnsByTable` changes as operations add, rename, or remove columns, so a
	later operation is checked against the schema the earlier ones leave.
	`snapshotColumnsByTable` keeps the model-declared columns unchanged.
**/
typedef RailsMigrationValidationContext = {
	columnsByTable:Map<String, Map<String, Bool>>,
	snapshotColumnsByTable:Map<String, Map<String, Bool>>,
	externalTables:Map<String, Bool>,

	/** The `belongs_to` keys of each known table. **/
	keysByTable:Map<String, Array<RailsModelKey>>,

	modelKeys:RailsMigrationModelKeys,

	/** The names that the known models do not have. `RailsMigrationNameHistory` reports them after the last migration. **/
	unknownNames:Array<RailsMigrationUnknownName>
}

/** Ordering facts of one emitted migration, kept for cross-migration checks. **/
typedef RailsEmittedMigration = {
	timestamp:String,
	className:String,
	source:String,
	pos:Position,
	createdTables:Array<String>,
	foreignKeys:Array<RailsMigrationForeignKeyRef>,

	/** The foreign keys that the migration adds and removes, and its SQLite table rebuilds, for `RailsMigrationForeignKeyLedger`. **/
	foreignKeyEvents:Array<RailsForeignKeyEvent>,

	disableDdlTransaction:Bool,

	/** True when `models` or `knownModels` checks the table names of the migration. **/
	checksTables:Bool,

	externalTables:Array<String>,

	/** The table names of the operations, for `RailsMigrationTableNames`. **/
	tableNames:RailsMigrationTableNameFacts,

	/** The models and the operations, for the checks that replay the history. **/
	history:RailsMigrationHistoryEntry,

	unknownNames:Array<RailsMigrationUnknownName>
}

/** One `name: value` entry of a metadata object literal, as the Haxe parser gives it. **/
private typedef RubyMetadataField = {
	field:String,
	expr:haxe.macro.Expr
}

/**
	Lowers `@:railsMigration` classes to Rails-native `db/migrate/*.rb` text.

	This module owns the whole migration surface: the metadata options, the
	typed `MigrationOperation` values and their column, index, reference, and
	constraint options, the table and column checks, the Ruby lines of each
	operation, and the cross-migration timestamp and foreign-key order checks.
	Rollback policy stays in `RailsMigrationSafety`, and `reversible` block
	layout stays in `RailsMigrationSyntax`.

	Contract with the compiler root:

	- The root calls `reset` at the start of each compilation, `prepare`
	  once for each `@:railsMigration` class, and `finish` once after the
	  last class. The root keeps the owned-file write.
	- The module reads typed Haxe literals only. It never lowers a general
	  expression and it reads no ambient compiler state, so every function
	  except the model lookups and the registry is static.
	- Model table names and column options come in through
	  `RailsMigrationModelMetadata`. The module never imports `RubyCompiler`.
	- Every diagnostic is a `Context.error` at the position of the offending
	  Haxe value. The functions then return a placeholder so that one compile
	  reports all the errors it can. Most cross-migration reports are
	  warnings unless their strict define is set: the duplicate foreign key of
	  `RailsMigrationForeignKeyLedger`, the SQLite table rebuild that fires an
	  `ON DELETE` action of `RailsMigrationSqliteRebuilds`, the default that
	  does not fit its column of `RailsMigrationDefaultTypes`, the faults of
	  `RailsMigrationModelTables`, the ignored `ifNotExists` of
	  `RailsMigrationSqliteExistence`, and the misspelled
	  table name of `RailsMigrationTableNames` in a migration without `models`
	  or `knownModels`. The last one reads the tables of all `@:railsModel`
	  classes of the compilation, in `finish` only.
**/
class RailsMigrationsCompiler {
	final modelMetadata:RailsMigrationModelMetadata;
	final modelKeys:RailsMigrationModelKeys;
	final modelTables:RailsMigrationModelTables;
	var emittedRailsMigrationPaths:Map<String, String> = [];
	var emittedRailsMigrations:Array<RailsEmittedMigration> = [];

	public function new(modelMetadata:RailsMigrationModelMetadata) {
		this.modelMetadata = modelMetadata;
		modelKeys = new RailsMigrationModelKeys(modelMetadata);
		modelTables = new RailsMigrationModelTables(modelMetadata, railsMigrationModelTypes);
	}

	/** Clears the per-compilation registry before Reflaxe starts a new run. **/
	public function reset():Void {
		emittedRailsMigrationPaths = [];
		emittedRailsMigrations = [];
		modelKeys.reset();
		modelTables.reset();
	}

	/**
		Validates one `@:railsMigration` class and returns its migration file.

		Returns null after it reports an error for a missing Rails mode, invalid
		options, or a second class that emits the same file. `source` is the full
		Haxe type name; diagnostics and the ownership manifest use it. A valid
		migration is also added to the registry, which then rechecks timestamp
		uniqueness and foreign-key order across all migrations seen so far.
	**/
	public function prepare(classType:ClassType, varFields:Array<ClassVarData>, railsMode:Bool, source:String):Null<RailsMigrationArtifactPlan> {
		if (!railsMode) {
			Context.error("@:railsMigration requires -D reflaxe_ruby_rails.", classType.pos);
			return null;
		}
		var config = railsMigrationConfig(classType, varFields);
		if (config == null) {
			return null;
		}
		var body = railsMigrationBody(config, RailsMigrationBackfill.modelLines(railsMigrationOperationsLiteral(varFields)));
		var fileName = config.timestamp + "_" + RubyNaming.fileName(config.className) + ".rb";
		var outputPath = "db/migrate/" + fileName;
		if (emittedRailsMigrationPaths.exists(outputPath)) {
			Context.error("@:railsMigration emits duplicate migration file " + outputPath + "; first emitted by "
				+ emittedRailsMigrationPaths.get(outputPath) + ".",
				classType.pos);
			return null;
		}
		registerRailsMigration(config, source, classType.pos, railsMigrationForeignKeyEvents(config, varFields, classType.pos),
			railsMigrationOperationsLiteral(varFields));
		emittedRailsMigrationPaths.set(outputPath, source);
		return {outputPath: outputPath, body: body, source: source};
	}

	function railsModelTableName(classType:ClassType):Null<String> {
		return modelMetadata.tableName(classType);
	}

	function railsColumnInfoFromField(field:ClassField):RailsColumnInfo {
		return modelMetadata.columnInfo(field);
	}

	static function quoteRubyStringForCode(value:String):String {
		return RubyStringLiteral.quote(value);
	}

	/** Records the ordering facts of one migration, then rechecks the whole registry. **/
	function registerRailsMigration(config:RailsMigrationConfig, source:String, pos:Position, foreignKeyEvents:Array<RailsForeignKeyEvent>,
			operations:Null<TypedExpr>):Void {
		var tableNames = RailsMigrationTableNames.facts(operations);
		var createdTables = [for (model in config.models) railsModelTableName(model)];
		emittedRailsMigrations.push({
			timestamp: config.timestamp,
			className: config.className,
			source: source,
			pos: pos,
			createdTables: createdTables,
			foreignKeys: railsMigrationForeignKeys(config),
			foreignKeyEvents: foreignKeyEvents,
			disableDdlTransaction: config.disableDdlTransaction,
			checksTables: config.models.length > 0 || config.knownModels.length > 0,
			externalTables: config.externalTables,
			tableNames: {
				references: tableNames.references,
				created: tableNames.created.concat(createdTables)
			},
			unknownNames: config.unknownNames,
			history: {
				timestamp: config.timestamp,
				source: source,
				models: config.models,
				knownModels: config.knownModels,
				externalTables: config.externalTables,
				operations: operations
			}
		});
		validateRailsMigrationRegistry();
	}

	/** The typed literal of the `static final operations` field, or null. **/
	static function railsMigrationOperationsLiteral(varFields:Array<ClassVarData>):Null<TypedExpr> {
		for (field in varFields) {
			if (field.isStatic && field.field.name == "operations") {
				return field.field.expr();
			}
		}
		return null;
	}

	/**
		Lists the foreign keys that one migration adds and removes: the
		`belongs_to` references of its `models` tables first, as in the emitted
		file, then its operations.
	**/
	function railsMigrationForeignKeyEvents(config:RailsMigrationConfig, varFields:Array<ClassVarData>, pos:Position):Array<RailsForeignKeyEvent> {
		var out:Array<RailsForeignKeyEvent> = [];
		for (model in config.models) {
			var table = railsModelTableName(model);
			for (key in railsMigrationKeyLines(model, config)) {
				if (key.toTable != null) {
					out.push(Add({
						fromTable: table,
						column: key.name,
						toTable: key.toTable,
						onDelete: null,
						pos: pos
					}));
				}
			}
		}
		for (field in varFields) {
			if (field.isStatic && field.field.name == "operations") {
				return out.concat(RailsMigrationForeignKeyLedger.events(field.field.expr()));
			}
		}
		return out;
	}

	/**
		Runs the checks that need every migration of the compilation. The root
		calls this once, after the last `prepare`.
	**/
	public function finish():Void {
		var duplicates = RailsMigrationForeignKeyLedger.check([
			for (migration in emittedRailsMigrations)
				{timestamp: migration.timestamp, source: migration.source, events: migration.foreignKeyEvents}
		]);
		RailsMigrationSqliteExistence.check([for (migration in emittedRailsMigrations) migration.history], duplicates);
		RailsMigrationSqliteRebuilds.check([
			for (migration in emittedRailsMigrations)
				{
					timestamp: migration.timestamp,
					source: migration.source,
					disableDdlTransaction: migration.disableDdlTransaction,
					events: migration.foreignKeyEvents
				}
		]);
		RailsMigrationTableNames.check([
			for (migration in emittedRailsMigrations)
				{
					source: migration.source,
					checked: migration.checksTables,
					externalTables: migration.externalTables,
					facts: migration.tableNames
				}
		], railsModelTables);
		RailsMigrationDefaultTypes.check([for (migration in emittedRailsMigrations) migration.history], railsMigrationModelTypes);
		RailsMigrationNameHistory.check([
			for (migration in emittedRailsMigrations)
				{history: migration.history, unknown: migration.unknownNames}
		], railsMigrationModelTypes);
		modelTables.check([for (migration in emittedRailsMigrations) migration.history]);
	}

	/** The table of a model and the types of its columns, for the checks that replay the history. **/
	function railsMigrationModelTypes(model:ClassType):RailsMigrationModelTypes {
		var types:Map<String, String> = [];
		for (field in model.fields.get()) {
			if (hasMeta(field.meta, ":railsColumn")) {
				var info = railsColumnInfoFromField(field);
				types.set(info.rubyName, info.railsType);
			}
		}
		if (hasMeta(model.meta, ":railsTimestamps")) {
			types.set("created_at", "datetime");
			types.set("updated_at", "datetime");
		}
		return {table: railsModelTableName(model), types: types};
	}

	/**
		Maps the table of each `@:railsModel` class of the compilation to the
		class name. A model that the compilation never types is not listed.
	**/
	function railsModelTables():Map<String, String> {
		var tables:Map<String, String> = [];
		for (moduleType in Context.getAllModuleTypes()) {
			switch (moduleType) {
				case TClassDecl(ref):
					var model = RubyTypeSnapshots.classOf(ref);
					var table = hasMeta(model.meta, ":railsModel") ? railsModelTableName(model) : null;
					if (table != null && !tables.exists(table)) {
						tables.set(table, model.module == model.name || StringTools.endsWith(model.module,
							"." + model.name) ? model.module : model.module + "." + model.name);
					}
				case _:
			}
		}
		return tables;
	}

	/**
		Checks every migration seen so far in this compilation.

		Timestamps must be unique. A foreign key must not name a table that a later
		migration creates. The check runs again after each migration because Reflaxe
		gives no fixed class order, so the offending pair can arrive in either order.
	**/
	function validateRailsMigrationRegistry():Void {
		var timestamps:Map<String, RailsEmittedMigration> = [];
		var tableCreators:Map<String, RailsEmittedMigration> = [];
		for (migration in emittedRailsMigrations) {
			if (timestamps.exists(migration.timestamp)) {
				var first = timestamps.get(migration.timestamp);
				Context.error("@:railsMigration timestamp "
					+ migration.timestamp
					+ " is already used by "
					+ first.source
					+ "; migration timestamps must be unique for deterministic Rails ordering.",
					migration.pos);
			}
			timestamps.set(migration.timestamp, migration);
			for (table in migration.createdTables) {
				if (!tableCreators.exists(table) || tableCreators.get(table).timestamp > migration.timestamp) {
					tableCreators.set(table, migration);
				}
			}
		}
		for (migration in emittedRailsMigrations) {
			for (foreignKey in migration.foreignKeys) {
				validateRailsMigrationForeignKeyTable(tableCreators, migration, foreignKey.fromTable, "source");
				validateRailsMigrationForeignKeyTable(tableCreators, migration, foreignKey.toTable, "target");
			}
		}
	}

	function validateRailsMigrationForeignKeyTable(tableCreators:Map<String, RailsEmittedMigration>, migration:RailsEmittedMigration, table:String,
			label:String):Void {
		var creator = tableCreators.get(table);
		if (creator != null && creator.timestamp > migration.timestamp) {
			Context.error("@:railsMigration foreign key "
				+ label
				+ " table \""
				+ table
				+ "\" is created by "
				+ creator.source
				+ " at "
				+ creator.timestamp
				+ ", after "
				+ migration.source
				+ " at "
				+ migration.timestamp
				+ ". Move the foreign key to a later migration or adjust timestamps.",
				migration.pos);
		}
	}

	/** Collects the table dependencies of a migration: model `belongs_to` columns plus its operations. **/
	function railsMigrationForeignKeys(config:RailsMigrationConfig):Array<RailsMigrationForeignKeyRef> {
		var out:Array<RailsMigrationForeignKeyRef> = [];
		for (model in config.models) {
			var table = railsModelTableName(model);
			var later = modelTables.laterAdditions(config.source, model);
			for (key in modelKeys.of(model)) {
				if (!later.columns.exists(key.column)) {
					out.push({fromTable: table, toTable: key.referencedTable});
				}
			}
		}
		for (operation in config.operations) {
			out = out.concat(operation.foreignKeys);
		}
		return out;
	}

	/**
		Parses the `@:railsMigration({...})` options and lowers the `operations` field.

		`models` create tables in this migration. `knownModels` and `externalTables`
		only make table and column names known to the operation checks. Returns null
		after it reports an invalid or missing option.
	**/
	function railsMigrationConfig(classType:ClassType, varFields:Array<ClassVarData>):Null<RailsMigrationConfig> {
		var entries = classType.meta.extract(":railsMigration");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			Context.error("@:railsMigration expects an options object with timestamp, className, and models.", classType.pos);
			return null;
		}
		var timestamp:Null<String> = null;
		var className:Null<String> = classType.name;
		var version = "7.1";
		var disableDdlTransaction = false;
		var modelPaths:Array<RailsMigrationModelName> = [];
		var knownModelPaths:Array<RailsMigrationModelName> = [];
		var externalTables:Array<String> = [];
		switch (entries[0].params[0].expr) {
			case EObjectDecl(fields):
				for (field in (fields : Array<RubyMetadataField>)) {
					switch (field.field) {
						case "timestamp":
							timestamp = metadataStringLiteral(field.expr);
						case "className" | "name":
							className = metadataStringLiteral(field.expr);
						case "version" | "migrationVersion":
							version = metadataStringLiteral(field.expr);
						case "disableDdlTransaction":
							disableDdlTransaction = metadataBoolLiteral(field.expr, "disableDdlTransaction");
						case "models":
							modelPaths = migrationModelNames(field.expr, "models");
						case "knownModels":
							knownModelPaths = migrationModelNames(field.expr, "knownModels");
						case "externalTables":
							externalTables = [
								for (table in metadataStringArray(field.expr, "externalTables"))
									safeRailsMigrationExternalTable(table, field.expr.pos)
							];
						case other:
							Context.error('@:railsMigration unknown option $other.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration expects an options object.", entries[0].params[0].pos);
		}
		if (timestamp == null || !~/^[0-9]{14}$/.match(timestamp)) {
			Context.error("@:railsMigration timestamp must be a 14-digit string.", classType.pos);
			return null;
		}
		if (className == null || className == "") {
			Context.error("@:railsMigration className must be a non-empty string.", classType.pos);
			return null;
		}
		if (!~/^[0-9]+[.][0-9]+$/.match(version)) {
			Context.error('@:railsMigration version must be a Rails migration version string such as "7.1" or "8.1".', classType.pos);
			return null;
		}
		var tableNames:Map<String, String> = [];
		var models = railsMigrationResolveModels(modelPaths, tableNames, classType, false);
		var knownModels = railsMigrationResolveModels(knownModelPaths, tableNames, classType, true);
		var validationContext = railsMigrationValidationContext(models, knownModels, externalTables);
		var operations = railsMigrationOperations(varFields, classType, validationContext, disableDdlTransaction);
		if (modelPaths.length == 0 && operations.length == 0) {
			Context.error("@:railsMigration models must include at least one model path unless typed operations are provided.", classType.pos);
			return null;
		}
		return {
			source: classType.pack.concat([classType.name]).join("."),
			timestamp: timestamp,
			className: className,
			version: version,
			disableDdlTransaction: disableDdlTransaction,
			models: models,
			knownModels: knownModels,
			externalTables: externalTables,
			operations: operations,
			unknownNames: validationContext == null ? [] : validationContext.unknownNames
		};
	}

	static function safeRailsMigrationExternalTable(table:String, pos:haxe.macro.Expr.Position):String {
		var normalized = RubyNaming.toMethodName(table);
		if (table == null || table == "" || table.indexOf("/") != -1 || table.indexOf("\\") != -1 || table.indexOf(".") != -1
			|| !~/^[a-z][a-z0-9_]*$/.match(normalized)) {
			Context.error('@:railsMigration externalTables entries must be safe Rails table identifiers such as "legacy_events".', pos);
		}
		return normalized;
	}

	function railsMigrationResolveModels(modelPaths:Array<RailsMigrationModelName>, tableNames:Map<String, String>, classType:ClassType,
			validationOnly:Bool):Array<ClassType> {
		var models:Array<ClassType> = [];
		for (named in modelPaths) {
			var path = named.path;
			var type = RailsMigrationModelLoading.find(path);
			switch (type == null ? null : Context.follow(type)) {
				case null:
					Context.error('@:railsMigration model "$path" is not a Haxe type. Write the full path of the model class, for example "models.Todo".',
						named.pos);
				case TInst(ref, _):
					var model = ref.get();
					if (!hasMeta(model.meta, ":railsModel")) {
						Context.error('@:railsMigration model "$path" must be annotated with @:railsModel.', classType.pos);
					}
					var tableName = railsModelTableName(model);
					if (!validationOnly && tableNames.exists(tableName)) {
						Context.error("@:railsMigration cannot create table \"" + tableName + "\" more than once; already provided by "
							+ tableNames.get(tableName) + ".",
							classType.pos);
					}
					if (!validationOnly) {
						tableNames.set(tableName, path);
					}
					models.push(model);
				case _:
					Context.error('@:railsMigration model "$path" must resolve to a class.', classType.pos);
			}
		}
		return models;
	}

	/**
		Builds the table and column facts for the operation checks.

		Returns null when the migration names no model. The operation checks then
		accept any table and column, because there is no schema to check against.
	**/
	function railsMigrationValidationContext(models:Array<ClassType>, knownModels:Array<ClassType>,
			externalTables:Array<String>):Null<RailsMigrationValidationContext> {
		if (models.length == 0 && knownModels.length == 0) {
			return null;
		}
		var columnsByTable:Map<String, Map<String, Bool>> = [];
		var snapshotColumnsByTable:Map<String, Map<String, Bool>> = [];
		var keysByTable:Map<String, Array<RailsModelKey>> = [];
		for (model in models.concat(knownModels)) {
			keysByTable.set(railsModelTableName(model), modelKeys.of(model));
		}
		for (model in models) {
			var table = railsModelTableName(model);
			var columns = railsMigrationModelColumns(model);
			columnsByTable.set(table, columns);
			snapshotColumnsByTable.set(table, columns.copy());
		}
		for (model in knownModels) {
			var table = railsModelTableName(model);
			if (!columnsByTable.exists(table)) {
				columnsByTable.set(table, railsMigrationModelColumns(model));
			}
		}
		var external:Map<String, Bool> = [];
		for (table in externalTables) {
			external.set(table, true);
		}
		return {
			columnsByTable: columnsByTable,
			snapshotColumnsByTable: snapshotColumnsByTable,
			externalTables: external,
			keysByTable: keysByTable,
			modelKeys: modelKeys,
			unknownNames: []
		};
	}

	function railsMigrationModelColumns(model:ClassType):Map<String, Bool> {
		var columns:Map<String, Bool> = [];
		for (field in model.fields.get()) {
			if (hasMeta(field.meta, ":railsColumn")) {
				columns.set(railsColumnInfoFromField(field).rubyName, true);
			}
		}
		for (key in modelKeys.of(model)) {
			columns.set(key.column, true);
		}
		if (hasMeta(model.meta, ":railsTimestamps")) {
			columns.set("created_at", true);
			columns.set("updated_at", true);
		}
		return columns;
	}

	/** Renders the migration file: the class header, the classes of `Backfill`, one `create_table` per model, then the operations. **/
	function railsMigrationBody(config:RailsMigrationConfig, backfillModels:Array<String>):String {
		var lines = ["# Generated by RailsHx from @:railsMigration.",
			"class "
			+ RubyNaming.toConstantName(config.className)
			+ " < ActiveRecord::Migration["
			+ config.version
			+ "]",
		];
		if (config.disableDdlTransaction) {
			lines.push("  disable_ddl_transaction!");
			lines.push("");
		}
		lines = lines.concat(backfillModels);
		lines.push("  def change");
		for (index in 0...config.models.length) {
			if (index > 0) {
				lines.push("");
			}
			appendRailsCreateTableMigration(lines, config.models[index], config);
		}
		// A foreign key needs its target table, so a key to a later table comes last.
		var laterKeys = [
			for (model in config.models)
				for (key in railsMigrationKeyLines(model, config))
					if (key.afterTables != null)
						"    " + key.afterTables
		];
		if (laterKeys.length > 0) {
			lines = lines.concat([""]).concat(laterKeys);
		}
		if (config.operations.length > 0) {
			if (config.models.length > 0) {
				lines.push("");
			}
			for (operation in config.operations) {
				for (line in operation.lines) {
					lines.push(line == "" ? "" : "    " + line);
				}
			}
		}
		lines.push("  end");
		lines.push("end");
		return lines.join("\n");
	}

	/**
		Appends the `create_table` block and the `add_index` lines of one model.
		A column or index that a later migration adds is not in the block; see
		`RailsMigrationModelTables`.
	**/
	function appendRailsCreateTableMigration(lines:Array<String>, model:ClassType, config:RailsMigrationConfig):Void {
		var tableName = railsModelTableName(model);
		var keys = railsMigrationKeyLines(model, config);
		var later = modelTables.laterAdditions(config.source, model);
		var polymorphicReferences = railsPolymorphicReferences(model, later);
		var timestamped = hasMeta(model.meta, ":railsTimestamps");
		for (comment in RailsMigrationModelTables.comments(later)) {
			lines.push("    " + comment);
		}
		lines.push("    create_table :" + tableName + modelKeys.tableOptions(model) + " do |t|");
		for (field in model.fields.get()) {
			if (!hasMeta(field.meta, ":railsColumn")) {
				continue;
			}
			var info = railsColumnInfoFromField(field);
			// `t.timestamps` writes the columns of the typed `createdAt` and `updatedAt`.
			var writtenElsewhere = (info.primaryKey && info.rubyName == "id")
				|| (timestamped && (info.rubyName == "created_at" || info.rubyName == "updated_at"));
			if (writtenElsewhere || later.columns.exists(info.rubyName)) {
				continue;
			}
			var key = Lambda.find(keys, key -> key.name == info.rubyName);
			var polymorphic = polymorphicReferences.get(info.rubyName);
			RailsColumnChecks.check(model, field, info, key == null && polymorphic == null);
			if (polymorphic != null) {
				// `t.references` writes both columns and their index.
				if (polymorphic.writes) {
					var options = ["polymorphic: true"].concat(railsMigrationColumnOptions(info, field.pos));
					lines.push("      t.references :" + polymorphic.name + railsMigrationOptionSuffix(options));
				}
			} else if (key != null) {
				lines.push("      " + key.column);
			} else {
				lines.push("      t."
					+ info.railsType
					+ " :"
					+ info.rubyName
					+ railsMigrationOptionSuffix(railsMigrationColumnOptions(info, field.pos)));
			}
		}
		var timestamps = timestamped ? RailsMigrationModelTables.timestampLines(later) : [];
		if (timestamps.length > 0) {
			lines.push("");
			for (line in timestamps) {
				lines.push("      " + line);
			}
		}
		var indexed = railsMigrationIndexes(model,
			name -> later.columns.exists(name)
				|| later.indexes.exists(name)
				|| StringTools.endsWith(name, "_id")
				&& Lambda.exists(keys, key -> key.name == name)
				|| polymorphicReferences.exists(name));
		for (key in keys) {
			if (key.foreignKey != null) {
				indexed.push(key.foreignKey);
			}
		}
		if (indexed.length > 0) {
			lines.push("");
			for (indexLine in indexed) {
				lines.push("      " + indexLine);
			}
		}
		lines.push("    end");
	}

	/** The Ruby of each key column of a model that is not a plain column, in the order of the fields. **/
	function railsMigrationKeyLines(model:ClassType, config:RailsMigrationConfig):Array<RailsModelKeyLines> {
		var additions = modelTables.laterAdditions(config.source, model);
		var out:Array<RailsModelKeyLines> = [];
		var table = railsModelTableName(model);
		var keys = modelKeys.of(model);
		var later = [
			for (other in config.models.slice(config.models.indexOf(model) + 1))
				railsModelTableName(other)
		];
		for (field in model.fields.get()) {
			var info = hasMeta(field.meta, ":railsColumn") ? railsColumnInfoFromField(field) : null;
			var key = info == null
				|| additions.columns.exists(info.rubyName) ? null : Lambda.find(keys, key -> key.column == info.rubyName);
			var lines = key == null ? null : modelKeys.lines(table, key, info, railsMigrationColumnOptions(info, field.pos), later,
				additions.indexes.exists(key.column));
			if (lines != null) {
				out.push(lines);
			}
		}
		return out;
	}

	/** Reads the `static final operations` field. A migration class without that field has no operations. **/
	static function railsMigrationOperations(varFields:Array<ClassVarData>, classType:ClassType, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool):Array<RailsMigrationOperationInfo> {
		var operationField:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.isStatic && field.field.name == "operations") {
				operationField = field;
				break;
			}
		}
		if (operationField == null) {
			return [];
		}
		var expr = operationField.field.expr();
		if (expr == null) {
			Context.error("@:railsMigration operations must be a static final Array<MigrationOperation> literal.", operationField.field.pos);
			return [];
		}
		return railsMigrationOperationArray(expr, "@:railsMigration operations", false, validation, allowConcurrentIndexes);
	}

	static function railsMigrationOperationArray(expr:TypedExpr, label:String, allowIrreversible:Bool, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool, ?inReversibleDown:Bool = false):Array<RailsMigrationOperationInfo> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var operations:Array<RailsMigrationOperationInfo> = [];
				for (value in values) {
					operations.push(railsMigrationOperationInfo(value, allowIrreversible, validation, allowConcurrentIndexes, inReversibleDown, values.length));
				}
				operations;
			case _:
				Context.error(label + " must be an Array<MigrationOperation> literal.", expr.pos);
				[];
		}
	}

	/**
		Lowers one `MigrationOperation` enum value to Ruby lines.

		The switch matches the constructor name and the argument count, because the
		typed AST gives enum constructors as names. Each branch checks its literal
		arguments, checks tables and columns against `validation`, and updates
		`validation` so that later operations see the changed schema. An operation
		that cannot be rolled back is an error unless `allowIrreversible` is true,
		which holds only inside an explicit `Reversible`.
	**/
	static function railsMigrationOperationInfo(expr:TypedExpr, allowIrreversible:Bool, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool, inReversibleDown:Bool, operationCount:Int):RailsMigrationOperationInfo {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				if (RailsMigrationSafety.requiresExplicitReversible(field.name, args.length)) {
					RailsMigrationSafety.requireExplicit(field.name, allowIrreversible, expr);
				}
				switch (field.name) {
					case "CreateTable" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "CreateTable table");
						railsMigrationCreateTableOperation(table, args[1], validation);
					case "ChangeTable" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "ChangeTable table");
						railsMigrationValidateTable(validation, table, "ChangeTable table", args[0]);
						railsMigrationChangeTableOperation(table, args[1], allowIrreversible, validation);
					case "CreateJoinTable" if (args.length == 3):
						var table1 = railsMigrationSymbolArg(args[0], "CreateJoinTable table1");
						var table2 = railsMigrationSymbolArg(args[1], "CreateJoinTable table2");
						railsMigrationValidateTable(validation, table1, "CreateJoinTable table1", args[0]);
						railsMigrationValidateTable(validation, table2, "CreateJoinTable table2", args[1]);
						railsMigrationOperation(["create_join_table :"
							+ table1
							+ ", :"
							+ table2
							+ railsMigrationOptionSuffix(railsMigrationJoinTableDslOptions(args[2], true))]);
					case "DropJoinTable" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("DropJoinTable", allowIrreversible, expr);
						var table1 = railsMigrationSymbolArg(args[0], "DropJoinTable table1");
						var table2 = railsMigrationSymbolArg(args[1], "DropJoinTable table2");
						railsMigrationValidateTable(validation, table1, "DropJoinTable table1", args[0]);
						railsMigrationValidateTable(validation, table2, "DropJoinTable table2", args[1]);
						railsMigrationOperation(["drop_join_table :"
							+ table1
							+ ", :"
							+ table2
							+ railsMigrationOptionSuffix(railsMigrationJoinTableDslOptions(args[2], false))]);
					case "CreateSchema" if (args.length == 2):
						var name = railsMigrationSchemaName(args[0], "CreateSchema name");
						railsMigrationOperation([
							"create_schema " + quoteRubyStringForCode(name) + railsMigrationOptionSuffix(railsMigrationSchemaDslOptions(args[1], true))
						]);
					case "DropSchema" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("DropSchema", allowIrreversible, expr);
						var name = railsMigrationSchemaName(args[0], "DropSchema name");
						railsMigrationOperation([
							"drop_schema " + quoteRubyStringForCode(name) + railsMigrationOptionSuffix(railsMigrationSchemaDslOptions(args[1], false))
						]);
					case "RenameSchema" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RenameSchema", allowIrreversible, expr);
						var from = railsMigrationSchemaName(args[0], "RenameSchema from");
						var to = railsMigrationSchemaName(args[1], "RenameSchema to");
						railsMigrationOperation([
							"rename_schema " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to)
						]);
					case "CreateEnum" if (args.length == 2):
						var name = railsMigrationEnumTypeName(args[0], "CreateEnum name");
						var values = railsMigrationEnumValuesArg(args[1], "CreateEnum values");
						railsMigrationOperation([
							"create_enum " + quoteRubyStringForCode(name) + ", " + railsMigrationRubyStringArray(values)
						]);
					case "DropEnum" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("DropEnum", allowIrreversible, expr);
						var name = railsMigrationEnumTypeName(args[0], "DropEnum name");
						var values = railsMigrationEnumValuesArg(args[1], "DropEnum values");
						railsMigrationOperation(["drop_enum "
							+ quoteRubyStringForCode(name)
							+ ", "
							+ railsMigrationRubyStringArray(values)
							+ railsMigrationOptionSuffix(railsMigrationEnumTypeDslOptions(args[2]))]);
					case "RenameEnum" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RenameEnum", allowIrreversible, expr);
						var from = railsMigrationEnumTypeName(args[0], "RenameEnum from");
						var to = railsMigrationEnumTypeName(args[1], "RenameEnum to");
						railsMigrationOperation([
							"rename_enum " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to)
						]);
					case "AddEnumValue" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddEnumValue", allowIrreversible, expr);
						var name = railsMigrationEnumTypeName(args[0], "AddEnumValue name");
						var value = railsMigrationEnumValueArg(args[1], "AddEnumValue value");
						railsMigrationOperation(["add_enum_value "
							+ quoteRubyStringForCode(name)
							+ ", "
							+ quoteRubyStringForCode(value)
							+ railsMigrationOptionSuffix(railsMigrationEnumValueDslOptions(args[2]))]);
					case "RenameEnumValue" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RenameEnumValue", allowIrreversible, expr);
						var name = railsMigrationEnumTypeName(args[0], "RenameEnumValue name");
						var from = railsMigrationEnumValueArg(args[1], "RenameEnumValue from");
						var to = railsMigrationEnumValueArg(args[2], "RenameEnumValue to");
						railsMigrationOperation(["rename_enum_value "
							+ quoteRubyStringForCode(name)
							+ ", from: "
							+ quoteRubyStringForCode(from)
							+ ", to: "
							+ quoteRubyStringForCode(to)]);
					case "EnableExtension" if (args.length == 1):
						var name = railsMigrationExtensionName(args[0], "EnableExtension name");
						railsMigrationOperation(["enable_extension " + quoteRubyStringForCode(name)]);
					case "DisableExtension" if (args.length == 1):
						var name = railsMigrationExtensionName(args[0], "DisableExtension name");
						railsMigrationOperation(["disable_extension " + quoteRubyStringForCode(name)]);
					case "AddColumn" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddColumn table");
						var name = railsMigrationSymbolArg(args[1], "AddColumn name");
						railsMigrationValidateTable(validation, table, "AddColumn table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumn name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation([
							"add_column :" + table + ", :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options)
						]);
					case "AddColumnWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "AddColumnWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "AddColumnWithDdl name");
						railsMigrationValidateTable(validation, table, "AddColumnWithDdl table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumnWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "AddColumnWithDdl options");
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation(["add_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions))]);
					case "AddColumnIfNotExists" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddColumnIfNotExists table");
						var name = railsMigrationSymbolArg(args[1], "AddColumnIfNotExists name");
						railsMigrationValidateTable(validation, table, "AddColumnIfNotExists table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumnIfNotExists name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation(RailsMigrationColumnGuard.addColumnLines(table, name, column.type, column.options));
					case "AddColumnIfNotExistsWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "AddColumnIfNotExistsWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "AddColumnIfNotExistsWithDdl name");
						railsMigrationValidateTable(validation, table, "AddColumnIfNotExistsWithDdl table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumnIfNotExistsWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "AddColumnIfNotExistsWithDdl options");
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation(RailsMigrationColumnGuard.addColumnLines(table, name, column.type, column.options.concat(ddlOptions)));
					case "RemoveColumn" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveColumn", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveColumn table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumn name");
						railsMigrationValidateTable(validation, table, "RemoveColumn table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumn name", args[1]);
						railsMigrationOperation(["remove_column :" + table + ", :" + name]);
					case "RemoveColumnIfExists" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveColumnIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnIfExists table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveColumnIfExists table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnIfExists name", args[1]);
						railsMigrationOperation(["remove_column :" + table + ", :" + name + ", if_exists: true"]);
					case "RemoveColumnWithType" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnWithType table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnWithType name");
						railsMigrationValidateTable(validation, table, "RemoveColumnWithType table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnWithType name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation([
							"remove_column :" + table + ", :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options)
						]);
					case "RemoveColumnWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveColumnWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "RemoveColumnWithDdl options");
						railsMigrationOperation(["remove_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions))]);
					case "RemoveColumnIfExistsWithType" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnIfExistsWithType table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnIfExistsWithType name");
						railsMigrationValidateTable(validation, table, "RemoveColumnIfExistsWithType table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnIfExistsWithType name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation(["remove_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(["if_exists: true"]))]);
					case "RemoveColumnIfExistsWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnIfExistsWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnIfExistsWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveColumnIfExistsWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnIfExistsWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "RemoveColumnIfExistsWithDdl options");
						railsMigrationOperation(["remove_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions).concat(["if_exists: true"]))]);
					case "RemoveColumns" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveColumns", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveColumns table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveColumns columns");
						railsMigrationValidateTable(validation, table, "RemoveColumns table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveColumns column", args[1]);
						}
						railsMigrationOperation([
							"remove_columns :" + table + ", " + [for (column in columns) ":" + column].join(", ")
						]);
					case "RemoveColumnsWithType" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnsWithType table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveColumnsWithType columns");
						railsMigrationValidateTable(validation, table, "RemoveColumnsWithType table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveColumnsWithType column", args[1]);
						}
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation(["remove_columns :"
							+ table
							+ ", "
							+ [for (columnName in columns) ":" + columnName].join(", ") +
								railsMigrationOptionSuffix(["type: :" + column.type].concat(column.options))]);
					case "ChangeColumn" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("ChangeColumn", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "ChangeColumn table");
						var name = railsMigrationSymbolArg(args[1], "ChangeColumn name");
						railsMigrationValidateTable(validation, table, "ChangeColumn table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeColumn name", args[1]);
						var column = railsMigrationColumnDsl(args[2], "ChangeColumn", true);
						railsMigrationOperation([
							"change_column :" + table + ", :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options)
						]);
					case "ChangeColumnWithDdl" if (args.length == 4):
						RailsMigrationSafety.requireExplicit("ChangeColumnWithDdl", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "ChangeColumnWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "ChangeColumnWithDdl name");
						railsMigrationValidateTable(validation, table, "ChangeColumnWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeColumnWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2], "ChangeColumnWithDdl", true);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "ChangeColumnWithDdl options");
						railsMigrationOperation(["change_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions))]);
					case "AddIndex" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddIndex table");
						var columnName = railsMigrationSymbolArg(args[1], "AddIndex column");
						railsMigrationValidateTable(validation, table, "AddIndex table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "AddIndex column", args[1]);
						var options = railsMigrationIndexDslOptions(args[2], table, validation, allowConcurrentIndexes);
						railsMigrationOperation(["add_index :" + table + ", :" + columnName + railsMigrationOptionSuffix(options)]);
					case "AddCompositeIndex" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddCompositeIndex table");
						var columns = railsMigrationSymbolArrayArg(args[1], "AddCompositeIndex columns");
						railsMigrationValidateTable(validation, table, "AddCompositeIndex table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "AddCompositeIndex column", args[1]);
						}
						var options = railsMigrationIndexDslOptions(args[2], table, validation, allowConcurrentIndexes);
						railsMigrationOperation(["add_index :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)]);
					case "EnableIndex" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("EnableIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "EnableIndex table");
						var name = railsMigrationSafeIdentifier(args[1], "EnableIndex name");
						railsMigrationValidateTable(validation, table, "EnableIndex table", args[0]);
						railsMigrationOperation(["enable_index :" + table + ", :" + name]);
					case "DisableIndex" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("DisableIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "DisableIndex table");
						var name = railsMigrationSafeIdentifier(args[1], "DisableIndex name");
						railsMigrationValidateTable(validation, table, "DisableIndex table", args[0]);
						railsMigrationOperation(["disable_index :" + table + ", :" + name]);
					case "RemoveIndex" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndex table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndex column");
						railsMigrationValidateTable(validation, table, "RemoveIndex table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndex column", args[1]);
						railsMigrationOperation(["remove_index :" + table + ", :" + columnName]);
					case "RemoveIndexWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexWithDdl table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndexWithDdl column");
						railsMigrationValidateTable(validation, table, "RemoveIndexWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndexWithDdl column", args[1]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + ", :" + columnName + railsMigrationOptionSuffix(ddlOptions)
						]);
					case "RemoveIndexIfExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexIfExists table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndexIfExists column");
						railsMigrationValidateTable(validation, table, "RemoveIndexIfExists table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndexIfExists column", args[1]);
						railsMigrationOperation(["remove_index :" + table + ", :" + columnName + ", if_exists: true"]);
					case "RemoveIndexIfExistsWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexIfExistsWithDdl table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndexIfExistsWithDdl column");
						railsMigrationValidateTable(validation, table, "RemoveIndexIfExistsWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndexIfExistsWithDdl column", args[1]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexIfExistsWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + ", :" + columnName + railsMigrationOptionSuffix(ddlOptions.concat(["if_exists: true"]))
						]);
					case "RemoveIndexExactly" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexExactly table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveIndexExactly columns");
						railsMigrationValidateTable(validation, table, "RemoveIndexExactly table", args[0]);
						for (column in columns)
							railsMigrationValidateColumn(validation, table, column, "RemoveIndexExactly column", args[1]);
						var restoration = railsMigrationIndexDslOptions(args[2], table, validation, allowConcurrentIndexes);
						var columnsRuby = "[" + [for (column in columns) ":" + column].join(", ") + "]";
						RailsMigrationSyntax.exactIndexRemoval(table, columnsRuby, restoration,
							RailsMigrationSafety.removalIfExists(args[3], "RemoveIndexExactly removal"));
					case "RemoveIndexByName" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByName table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByName name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByName table", args[0]);
						railsMigrationOperation(["remove_index :" + table + ", name: " + quoteRubyStringForCode(name)]);
					case "RemoveIndexByNameWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByNameWithDdl table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByNameWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByNameWithDdl table", args[0]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexByNameWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix(["name: " + quoteRubyStringForCode(name)].concat(ddlOptions))
						]);
					case "RemoveIndexByNameIfExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByNameIfExists table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByNameIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByNameIfExists table", args[0]);
						railsMigrationOperation([
							"remove_index :" + table + ", name: " + quoteRubyStringForCode(name) + ", if_exists: true"
						]);
					case "RemoveIndexByNameIfExistsWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByNameIfExistsWithDdl table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByNameIfExistsWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByNameIfExistsWithDdl table", args[0]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexByNameIfExistsWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix(["name: " + quoteRubyStringForCode(name)].concat(ddlOptions)
								.concat(["if_exists: true"]))
						]);
					case "RemoveCompositeIndex" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndex table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndex columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndex table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndex column", args[1]);
						}
						railsMigrationOperation([
							"remove_index :" + table + ", column: [" + [for (column in columns) ":" + column].join(", ") + "]"
						]);
					case "RemoveCompositeIndexWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndexWithDdl table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndexWithDdl columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndexWithDdl table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndexWithDdl column", args[1]);
						}
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveCompositeIndexWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix((["column: [" + [for (column in columns) ":" + column].join(", ")
								+ "]"]).concat(ddlOptions))
						]);
					case "RemoveCompositeIndexIfExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndexIfExists table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndexIfExists columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndexIfExists table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndexIfExists column", args[1]);
						}
						railsMigrationOperation([
							"remove_index :" + table + ", column: [" + [for (column in columns) ":" + column].join(", ") + "], if_exists: true"
						]);
					case "RemoveCompositeIndexIfExistsWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndexIfExistsWithDdl table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndexIfExistsWithDdl columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndexIfExistsWithDdl table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndexIfExistsWithDdl column", args[1]);
						}
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveCompositeIndexIfExistsWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix((["column: [" + [for (column in columns) ":" + column].join(", ")
								+ "]"]).concat(ddlOptions).concat(["if_exists: true"]))
						]);
					case "RenameIndex" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RenameIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RenameIndex table");
						var from = railsMigrationSafeIdentifier(args[1], "RenameIndex from");
						var to = railsMigrationSafeIdentifier(args[2], "RenameIndex to");
						railsMigrationValidateTable(validation, table, "RenameIndex table", args[0]);
						railsMigrationOperation([
							"rename_index :" + table + ", " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to)
						]);
					case "AddReference" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddReference table");
						var name = railsMigrationSymbolArg(args[1], "AddReference name");
						railsMigrationValidateTable(validation, table, "AddReference table", args[0]);
						railsMigrationValidateReference(validation, table, name, args[2]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						var columnName = name + "_id";
						railsMigrationRegisterColumn(validation, table, columnName);
						railsMigrationOperation(["add_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options)]);
					case "AddReferenceIfNotExists" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddReferenceIfNotExists table");
						var name = railsMigrationSymbolArg(args[1], "AddReferenceIfNotExists name");
						railsMigrationValidateTable(validation, table, "AddReferenceIfNotExists table", args[0]);
						railsMigrationValidateReference(validation, table, name, args[2]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						var columnName = name + "_id";
						railsMigrationRegisterColumn(validation, table, columnName);
						railsMigrationOperation([
							"add_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options.concat(["if_not_exists: true"]))
						]);
					case "RemoveReference" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveReference", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveReference table");
						var name = railsMigrationSymbolArg(args[1], "RemoveReference name");
						railsMigrationValidateTable(validation, table, "RemoveReference table", args[0]);
						railsMigrationValidateColumn(validation, table, name + "_id", "RemoveReference column", args[1]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						railsMigrationOperation([
							"remove_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options)
						]);
					case "RemoveReferenceIfExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveReferenceIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveReferenceIfExists table");
						var name = railsMigrationSymbolArg(args[1], "RemoveReferenceIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveReferenceIfExists table", args[0]);
						railsMigrationValidateColumn(validation, table, name + "_id", "RemoveReferenceIfExists column", args[1]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						railsMigrationOperation([
							"remove_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options.concat(["if_exists: true"]))
						]);
					case "AddForeignKey" if (args.length == 3):
						var fromTable = railsMigrationSymbolArg(args[0], "AddForeignKey fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "AddForeignKey toTable");
						railsMigrationValidateTable(validation, fromTable, "AddForeignKey fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "AddForeignKey toTable", args[1]);
						railsMigrationValidateDerivedColumn(validation, fromTable, toTable, args[2]);
						var options = railsMigrationForeignKeyDslOptions(args[2], validation, fromTable);
						railsMigrationOperation([
							"add_foreign_key :" + fromTable + ", :" + toTable + railsMigrationOptionSuffix(options)
						], [{fromTable: fromTable, toTable: toTable}]);
					case "ValidateForeignKey" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "ValidateForeignKey fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "ValidateForeignKey toTable");
						railsMigrationValidateTable(validation, fromTable, "ValidateForeignKey fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "ValidateForeignKey toTable", args[1]);
						railsMigrationValidationOperation(["validate_foreign_key :" + fromTable + ", :" + toTable], allowIrreversible);
					case "ValidateForeignKeyByName" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "ValidateForeignKeyByName fromTable");
						var name = railsMigrationSafeIdentifier(args[1], "ValidateForeignKeyByName name");
						railsMigrationValidateTable(validation, fromTable, "ValidateForeignKeyByName fromTable", args[0]);
						railsMigrationValidationOperation(["validate_foreign_key :" + fromTable + ", name: " + quoteRubyStringForCode(name)],
							allowIrreversible);
					case "RemoveForeignKey" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKey fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "RemoveForeignKey toTable");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKey fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "RemoveForeignKey toTable", args[1]);
						railsMigrationOperation(["remove_foreign_key :" + fromTable + ", :" + toTable]);
					case "RemoveForeignKeyIfExists" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyIfExists fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "RemoveForeignKeyIfExists toTable");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyIfExists fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "RemoveForeignKeyIfExists toTable", args[1]);
						railsMigrationOperation(["remove_foreign_key :" + fromTable + ", :" + toTable + ", if_exists: true"]);
					case "RemoveForeignKeyExactly" if (args.length == 4):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyExactly fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "RemoveForeignKeyExactly toTable");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyExactly fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "RemoveForeignKeyExactly toTable", args[1]);
						var restoration = railsMigrationForeignKeyDslOptions(args[2], validation, fromTable, false);
						RailsMigrationSyntax.exactForeignKeyRemoval(fromTable, toTable, restoration,
							RailsMigrationSafety.removalIfExists(args[3], "RemoveForeignKeyExactly removal"));
					case "RemoveForeignKeyByName" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyByName fromTable");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveForeignKeyByName name");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyByName fromTable", args[0]);
						railsMigrationOperation(["remove_foreign_key :" + fromTable + ", name: " + quoteRubyStringForCode(name)]);
					case "RemoveForeignKeyByNameIfExists" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyByNameIfExists fromTable");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveForeignKeyByNameIfExists name");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyByNameIfExists fromTable", args[0]);
						railsMigrationOperation([
							"remove_foreign_key :" + fromTable + ", name: " + quoteRubyStringForCode(name) + ", if_exists: true"
						]);
					case "RenameColumn" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RenameColumn", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RenameColumn table");
						var from = railsMigrationSymbolArg(args[1], "RenameColumn from");
						var to = railsMigrationSymbolArg(args[2], "RenameColumn to");
						railsMigrationValidateTable(validation, table, "RenameColumn table", args[0]);
						railsMigrationValidateColumn(validation, table, from, "RenameColumn from", args[1]);
						railsMigrationRegisterColumn(validation, table, to);
						railsMigrationOperation(["rename_column :" + table + ", :" + from + ", :" + to]);
					case "RenameColumnWithDdl" if (args.length == 4):
						RailsMigrationSafety.requireExplicit("RenameColumnWithDdl", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RenameColumnWithDdl table");
						var from = railsMigrationSymbolArg(args[1], "RenameColumnWithDdl from");
						var to = railsMigrationSymbolArg(args[2], "RenameColumnWithDdl to");
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "RenameColumnWithDdl options");
						railsMigrationValidateTable(validation, table, "RenameColumnWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, from, "RenameColumnWithDdl from", args[1]);
						railsMigrationRegisterColumn(validation, table, to);
						railsMigrationOperation([
							"rename_column :" + table + ", :" + from + ", :" + to + railsMigrationOptionSuffix(ddlOptions)
						]);
					case "RenameTable" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RenameTable", allowIrreversible, expr);
						var from = railsMigrationSymbolArg(args[0], "RenameTable from");
						var to = railsMigrationSymbolArg(args[1], "RenameTable to");
						railsMigrationValidateTable(validation, from, "RenameTable from", args[0]);
						railsMigrationOperation(["rename_table :" + from + ", :" + to]);
					case "ChangeNull" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "ChangeNull table");
						var name = railsMigrationSymbolArg(args[1], "ChangeNull name");
						var nullable = typedBoolLiteral(args[2], "ChangeNull nullable");
						railsMigrationValidateTable(validation, table, "ChangeNull table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeNull name", args[1]);
						railsMigrationOperation([
							"change_column_null :" + table + ", :" + name + ", " + (nullable ? "true" : "false")
						]);
					case "ChangeNullWithDefault" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "ChangeNullWithDefault table");
						var name = railsMigrationSymbolArg(args[1], "ChangeNullWithDefault name");
						var nullable = typedBoolLiteral(args[2], "ChangeNullWithDefault nullable");
						RailsMigrationDefaults.rejectRowValue(args[3], "ChangeNullWithDefault defaultValue");
						var defaultValue = railsMigrationDefaultValue(args[3], "ChangeNullWithDefault defaultValue");
						railsMigrationValidateTable(validation, table, "ChangeNullWithDefault table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeNullWithDefault name", args[1]);
						railsMigrationOperation([
							"change_column_null :" + table + ", :" + name + ", " + (nullable ? "true" : "false") + ", " + defaultValue
						]);
					case "ChangeDefault" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "ChangeDefault table");
						var name = railsMigrationSymbolArg(args[1], "ChangeDefault name");
						var from = railsMigrationDefaultValue(args[2], "ChangeDefault from");
						var to = railsMigrationDefaultValue(args[3], "ChangeDefault to");
						railsMigrationValidateTable(validation, table, "ChangeDefault table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeDefault name", args[1]);
						railsMigrationOperation([
							"change_column_default :" + table + ", :" + name + ", from: " + from + ", to: " + to
						]);
					case "ChangeColumnComment" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "ChangeColumnComment table");
						var name = railsMigrationSymbolArg(args[1], "ChangeColumnComment name");
						var from = railsMigrationCommentValue(args[2], "ChangeColumnComment from");
						var to = railsMigrationCommentValue(args[3], "ChangeColumnComment to");
						railsMigrationValidateTable(validation, table, "ChangeColumnComment table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeColumnComment name", args[1]);
						railsMigrationOperation([
							"change_column_comment :" + table + ", :" + name + ", from: " + from + ", to: " + to
						]);
					case "ChangeTableComment" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "ChangeTableComment table");
						var from = railsMigrationCommentValue(args[1], "ChangeTableComment from");
						var to = railsMigrationCommentValue(args[2], "ChangeTableComment to");
						railsMigrationValidateTable(validation, table, "ChangeTableComment table", args[0]);
						railsMigrationOperation(["change_table_comment :" + table + ", from: " + from + ", to: " + to]);
					case "AddTimestamps" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "AddTimestamps table");
						railsMigrationValidateTable(validation, table, "AddTimestamps table", args[0]);
						railsMigrationOperation([
							"add_timestamps :" + table + railsMigrationOptionSuffix(railsMigrationTimestampDslOptions(args[1]))
						]);
					case "AddTimestampsIfNotExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "AddTimestampsIfNotExists table");
						railsMigrationValidateTable(validation, table, "AddTimestampsIfNotExists table", args[0]);
						railsMigrationOperation(RailsMigrationColumnGuard.addTimestampsLines(table, railsMigrationTimestampDslOptions(args[1])));
					case "RemoveTimestamps" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveTimestamps table");
						railsMigrationValidateTable(validation, table, "RemoveTimestamps table", args[0]);
						railsMigrationOperation([
							"remove_timestamps :" + table + railsMigrationOptionSuffix(railsMigrationTimestampDslOptions(args[1]))
						]);
					case "AddCheckConstraint" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddCheckConstraint table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration AddCheckConstraint expression must be a non-empty literal string.", args[1].pos);
						}
						var options = railsMigrationCheckConstraintDslOptions(args[2]);
						railsMigrationValidateTable(validation, table, "AddCheckConstraint table", args[0]);
						railsMigrationOperation(["add_check_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(options)]);
					case "ValidateCheckConstraint" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "ValidateCheckConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "ValidateCheckConstraint name");
						railsMigrationValidateTable(validation, table, "ValidateCheckConstraint table", args[0]);
						railsMigrationValidationOperation([
							"validate_check_constraint :" + table + ", name: " + quoteRubyStringForCode(name)
						], allowIrreversible);
					case "ValidateConstraint" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "ValidateConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "ValidateConstraint name");
						railsMigrationValidateTable(validation, table, "ValidateConstraint table", args[0]);
						railsMigrationValidationOperation(["validate_constraint :" + table + ", " + quoteRubyStringForCode(name)], allowIrreversible);
					case "RemoveConstraint" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveConstraint name");
						railsMigrationValidateTable(validation, table, "RemoveConstraint table", args[0]);
						railsMigrationOperation(["remove_constraint :" + table + ", " + quoteRubyStringForCode(name)]);
					case "RemoveCheckConstraint" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveCheckConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveCheckConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveCheckConstraint name");
						railsMigrationValidateTable(validation, table, "RemoveCheckConstraint table", args[0]);
						railsMigrationOperation(["remove_check_constraint :" + table + ", name: " + quoteRubyStringForCode(name)]);
					case "RemoveCheckConstraintIfExists" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveCheckConstraintIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveCheckConstraintIfExists table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveCheckConstraintIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveCheckConstraintIfExists table", args[0]);
						railsMigrationOperation([
							"remove_check_constraint :" + table + ", name: " + quoteRubyStringForCode(name) + ", if_exists: true"
						]);
					case "AddUniqueConstraint" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddUniqueConstraint table");
						var columns = railsMigrationSymbolArrayArg(args[1], "AddUniqueConstraint columns");
						railsMigrationValidateTable(validation, table, "AddUniqueConstraint table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "AddUniqueConstraint column", args[1]);
						}
						var options = railsMigrationUniqueConstraintDslOptions(args[2]);
						railsMigrationOperation(["add_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)]);
					case "AddUniqueConstraintIfNotExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddUniqueConstraintIfNotExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "AddUniqueConstraintIfNotExists table");
						var columns = railsMigrationSymbolArrayArg(args[1], "AddUniqueConstraintIfNotExists columns");
						railsMigrationValidateTable(validation, table, "AddUniqueConstraintIfNotExists table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "AddUniqueConstraintIfNotExists column", args[1]);
						}
						var info = railsMigrationUniqueConstraintDslInfo(args[2]);
						railsMigrationOperation([RailsMigrationSyntax.constraintGuard("unless", "unique", table, quoteRubyStringForCode(info.name)),
							"  add_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "AddUniqueConstraintUsingIndex" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddUniqueConstraintUsingIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "AddUniqueConstraintUsingIndex table");
						var indexName = railsMigrationSafeIdentifier(args[1], "AddUniqueConstraintUsingIndex indexName");
						railsMigrationValidateTable(validation, table, "AddUniqueConstraintUsingIndex table", args[0]);
						var options = railsMigrationUniqueConstraintDslOptions(args[2]).concat(["using_index: " + quoteRubyStringForCode(indexName)]);
						railsMigrationOperation(["add_unique_constraint :" + table + railsMigrationOptionSuffix(options)]);
					case "RemoveUniqueConstraint" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveUniqueConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveUniqueConstraint table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveUniqueConstraint columns");
						railsMigrationValidateTable(validation, table, "RemoveUniqueConstraint table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveUniqueConstraint column", args[1]);
						}
						var options = railsMigrationUniqueConstraintDslOptions(args[2]);
						railsMigrationOperation(["remove_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)]);
					case "RemoveUniqueConstraintIfExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveUniqueConstraintIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveUniqueConstraintIfExists table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveUniqueConstraintIfExists columns");
						railsMigrationValidateTable(validation, table, "RemoveUniqueConstraintIfExists table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveUniqueConstraintIfExists column", args[1]);
						}
						var info = railsMigrationUniqueConstraintDslInfo(args[2]);
						railsMigrationOperation([RailsMigrationSyntax.constraintGuard("if", "unique", table, quoteRubyStringForCode(info.name)),
							"  remove_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "AddExclusionConstraint" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddExclusionConstraint table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration AddExclusionConstraint expression must be a non-empty literal string.", args[1].pos);
						}
						var options = railsMigrationExclusionConstraintDslOptions(args[2]);
						railsMigrationValidateTable(validation, table, "AddExclusionConstraint table", args[0]);
						railsMigrationOperation(["add_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(options)]);
					case "AddExclusionConstraintIfNotExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddExclusionConstraintIfNotExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "AddExclusionConstraintIfNotExists table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration AddExclusionConstraintIfNotExists expression must be a non-empty literal string.", args[1].pos);
						}
						var info = railsMigrationExclusionConstraintDslInfo(args[2]);
						railsMigrationValidateTable(validation, table, "AddExclusionConstraintIfNotExists table", args[0]);
						railsMigrationOperation([RailsMigrationSyntax.constraintGuard("unless", "exclusion", table, quoteRubyStringForCode(info.name)),
							"  add_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "RemoveExclusionConstraint" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveExclusionConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveExclusionConstraint table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration RemoveExclusionConstraint expression must be a non-empty literal string.", args[1].pos);
						}
						var options = railsMigrationExclusionConstraintDslOptions(args[2]);
						railsMigrationValidateTable(validation, table, "RemoveExclusionConstraint table", args[0]);
						railsMigrationOperation(["remove_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(options)]);
					case "RemoveExclusionConstraintIfExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveExclusionConstraintIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveExclusionConstraintIfExists table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration RemoveExclusionConstraintIfExists expression must be a non-empty literal string.", args[1].pos);
						}
						var info = railsMigrationExclusionConstraintDslInfo(args[2]);
						railsMigrationValidateTable(validation, table, "RemoveExclusionConstraintIfExists table", args[0]);
						railsMigrationOperation([RailsMigrationSyntax.constraintGuard("if", "exclusion", table, quoteRubyStringForCode(info.name)),
							"  remove_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "DropTable" if (args.length == 1):
						RailsMigrationSafety.requireExplicit("DropTable", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "DropTable table");
						railsMigrationValidateTable(validation, table, "DropTable table", args[0]);
						railsMigrationOperation(["drop_table :" + table]);
					case "DropTableIfExists" if (args.length == 1):
						RailsMigrationSafety.requireExplicit("DropTableIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "DropTableIfExists table");
						railsMigrationValidateTable(validation, table, "DropTableIfExists table", args[0]);
						railsMigrationOperation(["drop_table :" + table + ", if_exists: true"]);
					case "ExecuteSql" if (args.length == 2):
						railsMigrationUnsafeSqlOperation("ExecuteSql", args[0], args[1], expr);
					case "DataMigration" if (args.length == 2):
						railsMigrationUnsafeSqlOperation("DataMigration", args[0], args[1], expr);
					case "Backfill" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "Backfill table");
						var name = railsMigrationSymbolArg(args[1], "Backfill column");
						railsMigrationValidateTable(validation, table, "Backfill table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "Backfill column", args[1]);
						for (source in RailsMigrationBackfill.sources(args[2])) {
							railsMigrationValidateColumn(validation, table, railsMigrationSymbolArg(source.expr, "Backfill ColumnPart"),
								"Backfill ColumnPart", source.expr);
						}
						// The rollback keeps the values, so only `Reversible` can give the operation a down direction.
						railsMigrationValidationOperation(RailsMigrationBackfill.lines(table, name, args[2], args[3]), allowIrreversible);
					case "Irreversible" if (args.length == 1):
						var reason = RailsMigrationSafety.irreversibleReason(args[0], inReversibleDown, operationCount, expr);
						railsMigrationOperation(["raise ActiveRecord::IrreversibleMigration, " + quoteRubyStringForCode(reason)]);
					case "Reversible" if (args.length == 2):
						railsMigrationReversibleOperation(args[0], args[1], validation, allowConcurrentIndexes);
					case _:
						Context.error("@:railsMigration unsupported MigrationOperation " + field.name + ".", expr.pos);
						railsMigrationOperation(["# unsupported RailsHx migration operation"]);
				}
			case _:
				Context.error("@:railsMigration operations must contain MigrationOperation enum values.", expr.pos);
				railsMigrationOperation(["# invalid RailsHx migration operation"]);
		}
	}

	static function railsMigrationCreateTableOperation(table:String, optionsExpr:TypedExpr,
			validation:Null<RailsMigrationValidationContext>):RailsMigrationOperationInfo {
		var bodyLines:Array<String> = [];
		var options:Array<String> = [];
		var timestamps = false;
		var hasIdOption = false;
		var hasIdType = false;
		var hasPrimaryKey = false;
		var hasPrimaryKeys = false;
		switch (unwrapTypedExpr(optionsExpr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							for (item in railsMigrationCreateTableItems(field.expr, table, validation)) {
								bodyLines.push("  " + item);
							}
						case "timestamps":
							timestamps = typedBoolLiteral(field.expr, "CreateTable timestamps");
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "CreateTable ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "id":
							hasIdOption = true;
							if (!typedBoolLiteral(field.expr, "CreateTable id")) {
								options.push("id: false");
							}
						case "idType":
							hasIdType = true;
							options.push("id: :" + railsMigrationPrimaryKeyType(field.expr, "CreateTable idType"));
						case "primaryKey":
							hasPrimaryKey = true;
							options.push("primary_key: :" + railsMigrationSymbolArg(field.expr, "CreateTable primaryKey"));
						case "primaryKeys":
							hasPrimaryKeys = true;
							var keys = railsMigrationSymbolArrayArg(field.expr, "CreateTable primaryKeys");
							options.push("primary_key: [" + [for (key in keys) ":" + key].join(", ") + "]");
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "CreateTable comment")));
						case "temporary":
							if (typedBoolLiteral(field.expr, "CreateTable temporary")) {
								options.push("temporary: true");
							}
						case _:
							Context.error("@:railsMigration unknown CreateTable option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration CreateTable options must be an object literal.", optionsExpr.pos);
		}
		if (hasPrimaryKey && hasPrimaryKeys) {
			Context.error("@:railsMigration CreateTable options cannot include both primaryKey and primaryKeys.", optionsExpr.pos);
		}
		if (hasIdOption && hasIdType) {
			Context.error("@:railsMigration CreateTable options cannot include both id and idType.", optionsExpr.pos);
		}
		if (timestamps) {
			bodyLines.push("");
			bodyLines.push("  t.timestamps");
		}
		var lines = ["create_table :" + table + railsMigrationOptionSuffix(options) + " do |t|"];
		lines = lines.concat(bodyLines);
		lines.push("end");
		return railsMigrationOperation(lines);
	}

	static function railsMigrationChangeTableOperation(table:String, optionsExpr:TypedExpr, allowIrreversible:Bool,
			validation:Null<RailsMigrationValidationContext>):RailsMigrationOperationInfo {
		var bodyLines:Array<String> = [];
		var options:Array<String> = [];
		var hasBody = false;
		var hasTimestamps = false;
		var hasRemoveTimestamps = false;
		var validationOperationCount = 0;
		var foreignKeys:Array<RailsMigrationForeignKeyRef> = [];
		switch (unwrapTypedExpr(optionsExpr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							for (item in railsMigrationChangeTableItems(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "changeColumns":
							RailsMigrationSafety.requireExplicit("ChangeTable changeColumns", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableChangeColumns(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "changeDefaults":
							for (item in railsMigrationChangeTableChangeDefaults(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "changeNulls":
							for (item in railsMigrationChangeTableChangeNulls(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "renameColumns":
							RailsMigrationSafety.requireExplicit("ChangeTable renameColumns", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRenameColumns(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "renameIndexes":
							RailsMigrationSafety.requireExplicit("ChangeTable renameIndexes", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRenameIndexes(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "checkConstraints":
							for (item in railsMigrationChangeTableCheckConstraints(field.expr)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "validateCheckConstraints":
							for (name in railsMigrationSafeIdentifierArrayArg(field.expr, "ChangeTable validateCheckConstraints")) {
								bodyLines.push("  t.validate_check_constraint " + quoteRubyStringForCode(name));
								hasBody = true;
								validationOperationCount++;
							}
						case "validateConstraints":
							for (name in railsMigrationSafeIdentifierArrayArg(field.expr, "ChangeTable validateConstraints")) {
								bodyLines.push("  t.validate_constraint " + quoteRubyStringForCode(name));
								hasBody = true;
								validationOperationCount++;
							}
						case "foreignKeys":
							for (item in railsMigrationChangeTableForeignKeys(field.expr, table, validation)) {
								for (line in item.lines) {
									bodyLines.push("  " + line);
								}
								foreignKeys.push({fromTable: table, toTable: item.toTable});
								hasBody = true;
							}
						case "uniqueConstraints":
							for (item in railsMigrationChangeTableUniqueConstraints(field.expr, table, validation, "uniqueConstraints")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "uniqueConstraintsIfNotExists":
							RailsMigrationSafety.requireExplicit("ChangeTable uniqueConstraintsIfNotExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedUniqueConstraints(field.expr, table, validation, "uniqueConstraintsIfNotExists",
								"unless", "t.unique_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "exclusionConstraints":
							for (item in railsMigrationChangeTableExclusionConstraints(field.expr, "exclusionConstraints", "t.exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "exclusionConstraintsIfNotExists":
							RailsMigrationSafety.requireExplicit("ChangeTable exclusionConstraintsIfNotExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedExclusionConstraints(field.expr, table, "exclusionConstraintsIfNotExists", "unless",
								"t.exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeCheckConstraints":
							RailsMigrationSafety.requireExplicit("ChangeTable removeCheckConstraints", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveCheckConstraints(field.expr)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeColumns":
							for (item in railsMigrationChangeTableRemoveColumns(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeForeignKeys":
							RailsMigrationSafety.requireExplicit("ChangeTable removeForeignKeys", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveForeignKeys(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeReferences":
							RailsMigrationSafety.requireExplicit("ChangeTable removeReferences", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveReferences(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeUniqueConstraints":
							RailsMigrationSafety.requireExplicit("ChangeTable removeUniqueConstraints", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveUniqueConstraints(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeUniqueConstraintsIfExists":
							RailsMigrationSafety.requireExplicit("ChangeTable removeUniqueConstraintsIfExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedUniqueConstraints(field.expr, table, validation, "removeUniqueConstraintsIfExists",
								"if", "t.remove_unique_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeExclusionConstraints":
							RailsMigrationSafety.requireExplicit("ChangeTable removeExclusionConstraints", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableExclusionConstraints(field.expr, "removeExclusionConstraints",
								"t.remove_exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeExclusionConstraintsIfExists":
							RailsMigrationSafety.requireExplicit("ChangeTable removeExclusionConstraintsIfExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedExclusionConstraints(field.expr, table, "removeExclusionConstraintsIfExists", "if",
								"t.remove_exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeIndexes":
							for (item in railsMigrationChangeTableRemoveIndexes(field.expr, table, validation)) {
								for (line in item) {
									bodyLines.push("  " + line);
								}
								hasBody = true;
							}
						case "bulk":
							if (typedBoolLiteral(field.expr, "ChangeTable bulk")) {
								options.push("bulk: true");
							}
						case "timestamps":
							hasTimestamps = true;
							bodyLines.push("  t.timestamps" + railsMigrationCommandOptionSuffix(railsMigrationTimestampDslOptions(field.expr)));
							hasBody = true;
						case "removeTimestamps":
							hasRemoveTimestamps = true;
							bodyLines.push("  t.remove_timestamps" + railsMigrationCommandOptionSuffix(railsMigrationTimestampDslOptions(field.expr)));
							hasBody = true;
						case _:
							Context.error("@:railsMigration unknown ChangeTable option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable options must be an object literal.", optionsExpr.pos);
		}
		if (!hasBody) {
			Context.error("@:railsMigration ChangeTable requires at least one typed column/default/null change, column/index rename, constraint, column/reference/index item, typed removal, or timestamp operation.",
				optionsExpr.pos);
		}
		if (hasTimestamps && hasRemoveTimestamps) {
			Context.error("@:railsMigration ChangeTable cannot include both timestamps and removeTimestamps.", optionsExpr.pos);
		}
		RailsMigrationSafety.rejectMixedChangeTable(validationOperationCount, bodyLines.length, optionsExpr);
		var lines = ["change_table :" + table + railsMigrationOptionSuffix(options) + " do |t|"];
		lines = lines.concat(bodyLines);
		lines.push("end");
		return validationOperationCount > 0 ? railsMigrationValidationOperation(lines, allowIrreversible,
			foreignKeys) : railsMigrationOperation(lines, foreignKeys);
	}

	static function railsMigrationChangeTableChangeColumns(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableChangeColumn(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable changeColumns must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable changeColumns must be an Array<ChangeTableChangeColumn> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableChangeColumn(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var columnExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "column":
							columnExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable changeColumns option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable changeColumns entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable changeColumns entry requires name.", expr.pos);
			return "t.change :invalid, :string";
		}
		if (columnExpr == null) {
			Context.error("@:railsMigration ChangeTable changeColumns entry requires column.", expr.pos);
			return "t.change :invalid, :string";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable changeColumns name");
		railsMigrationValidateColumn(validation, table, name, "ChangeTable changeColumns name", nameExpr);
		var column = railsMigrationColumnDsl(columnExpr, "ChangeTable changeColumns column", true);
		return "t.change :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options);
	}

	static function railsMigrationChangeTableChangeDefaults(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableChangeDefault(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable changeDefaults must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable changeDefaults must be an Array<ChangeTableChangeDefault> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableChangeDefault(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var fromExpr:Null<TypedExpr> = null;
		var toExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "from":
							fromExpr = field.expr;
						case "to":
							toExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable changeDefaults option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable changeDefaults entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable changeDefaults entry requires name.", expr.pos);
			return "t.change_default :invalid, from: nil, to: nil";
		}
		if (fromExpr == null) {
			Context.error("@:railsMigration ChangeTable changeDefaults entry requires from.", expr.pos);
			return "t.change_default :invalid, from: nil, to: nil";
		}
		if (toExpr == null) {
			Context.error("@:railsMigration ChangeTable changeDefaults entry requires to.", expr.pos);
			return "t.change_default :invalid, from: nil, to: nil";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable changeDefaults name");
		railsMigrationValidateColumn(validation, table, name, "ChangeTable changeDefaults name", nameExpr);
		var from = railsMigrationDefaultValue(fromExpr, "ChangeTable changeDefaults from");
		var to = railsMigrationDefaultValue(toExpr, "ChangeTable changeDefaults to");
		return "t.change_default :" + name + ", from: " + from + ", to: " + to;
	}

	static function railsMigrationChangeTableChangeNulls(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableChangeNull(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable changeNulls must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable changeNulls must be an Array<ChangeTableChangeNull> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableChangeNull(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var nullableExpr:Null<TypedExpr> = null;
		var defaultValueExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "nullable":
							nullableExpr = field.expr;
						case "defaultValue":
							defaultValueExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable changeNulls option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable changeNulls entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable changeNulls entry requires name.", expr.pos);
			return "t.change_null :invalid, true";
		}
		if (nullableExpr == null) {
			Context.error("@:railsMigration ChangeTable changeNulls entry requires nullable.", expr.pos);
			return "t.change_null :invalid, true";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable changeNulls name");
		railsMigrationValidateColumn(validation, table, name, "ChangeTable changeNulls name", nameExpr);
		var nullable = typedBoolLiteral(nullableExpr, "ChangeTable changeNulls nullable");
		var line = "t.change_null :" + name + ", " + (nullable ? "true" : "false");
		if (defaultValueExpr != null) {
			RailsMigrationDefaults.rejectRowValue(defaultValueExpr, "ChangeTable changeNulls defaultValue");
			line += ", " + railsMigrationDefaultValue(defaultValueExpr, "ChangeTable changeNulls defaultValue");
		}
		return line;
	}

	static function railsMigrationChangeTableRenameColumns(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRenameColumn(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable renameColumns must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable renameColumns must be an Array<ChangeTableRenameColumn> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRenameColumn(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var fromExpr:Null<TypedExpr> = null;
		var toExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "from":
							fromExpr = field.expr;
						case "to":
							toExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable renameColumns option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable renameColumns entries must be object literals.", expr.pos);
		}
		if (fromExpr == null) {
			Context.error("@:railsMigration ChangeTable renameColumns entry requires from.", expr.pos);
			return "t.rename :invalid, :invalid";
		}
		if (toExpr == null) {
			Context.error("@:railsMigration ChangeTable renameColumns entry requires to.", expr.pos);
			return "t.rename :invalid, :invalid";
		}
		var from = railsMigrationSymbolArg(fromExpr, "ChangeTable renameColumns from");
		var to = railsMigrationSymbolArg(toExpr, "ChangeTable renameColumns to");
		railsMigrationValidateColumn(validation, table, from, "ChangeTable renameColumns from", fromExpr);
		return "t.rename :" + from + ", :" + to;
	}

	static function railsMigrationChangeTableRenameIndexes(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRenameIndex(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable renameIndexes must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable renameIndexes must be an Array<ChangeTableRenameIndex> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRenameIndex(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var fromExpr:Null<TypedExpr> = null;
		var toExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "from":
							fromExpr = field.expr;
						case "to":
							toExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable renameIndexes option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable renameIndexes entries must be object literals.", expr.pos);
		}
		if (fromExpr == null) {
			Context.error("@:railsMigration ChangeTable renameIndexes entry requires from.", expr.pos);
			return "t.rename_index \"invalid\", \"invalid\"";
		}
		if (toExpr == null) {
			Context.error("@:railsMigration ChangeTable renameIndexes entry requires to.", expr.pos);
			return "t.rename_index \"invalid\", \"invalid\"";
		}
		var from = railsMigrationSafeIdentifier(fromExpr, "ChangeTable renameIndexes from");
		var to = railsMigrationSafeIdentifier(toExpr, "ChangeTable renameIndexes to");
		return "t.rename_index " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to);
	}

	static function railsMigrationChangeTableCheckConstraints(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableCheckConstraint(value));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable checkConstraints must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable checkConstraints must be an Array<ChangeTableCheckConstraint> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableCheckConstraint(expr:TypedExpr):String {
		var expressionExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "expression":
							expressionExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable checkConstraints option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable checkConstraints entries must be object literals.", expr.pos);
		}
		if (expressionExpr == null) {
			Context.error("@:railsMigration ChangeTable checkConstraints entry requires expression.", expr.pos);
			return "t.check_constraint \"\"";
		}
		if (optionsExpr == null) {
			Context.error("@:railsMigration ChangeTable checkConstraints entry requires options.", expr.pos);
			return "t.check_constraint \"\"";
		}
		var expression = typedStringLiteral(expressionExpr);
		if (expression == null || expression == "") {
			Context.error("@:railsMigration ChangeTable checkConstraints expression must be a non-empty literal string.", expressionExpr.pos);
		}
		return "t.check_constraint "
			+ quoteRubyStringForCode(expression == null ? "" : expression)
			+ railsMigrationOptionSuffix(railsMigrationCheckConstraintDslOptions(optionsExpr));
	}

	static function railsMigrationChangeTableForeignKeys(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):Array<{lines:Array<String>, toTable:String}> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<{lines:Array<String>, toTable:String}> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableForeignKey(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable foreignKeys must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable foreignKeys must be an Array<ChangeTableForeignKey> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableForeignKey(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):{lines:Array<String>, toTable:String} {
		var toTableExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "toTable":
							toTableExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable foreignKeys option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable foreignKeys entries must be object literals.", expr.pos);
		}
		if (toTableExpr == null) {
			Context.error("@:railsMigration ChangeTable foreignKeys entry requires toTable.", expr.pos);
			return {lines: ["t.foreign_key :invalid"], toTable: "invalid"};
		}
		if (optionsExpr == null) {
			Context.error("@:railsMigration ChangeTable foreignKeys entry requires options.", expr.pos);
			return {lines: ["t.foreign_key :invalid"], toTable: "invalid"};
		}
		var toTable = railsMigrationSymbolArg(toTableExpr, "ChangeTable foreignKeys toTable");
		railsMigrationValidateTable(validation, toTable, "ChangeTable foreignKeys toTable", toTableExpr);
		railsMigrationValidateDerivedColumn(validation, table, toTable, optionsExpr);
		var info = railsMigrationForeignKeyDslInfo(optionsExpr, validation, table);
		var commandOptions = [for (option in info.options) if (option != "if_not_exists: true") option];
		var command = "t.foreign_key :" + toTable + railsMigrationOptionSuffix(commandOptions);
		if (info.ifNotExists) {
			return {
				lines: [
					"unless t.foreign_key_exists?(:" + toTable + railsMigrationOptionSuffix(commandOptions) + ")",
					"  " + command,
					"end"
				],
				toTable: toTable
			};
		}
		return {
			lines: [command],
			toTable: toTable
		};
	}

	static function railsMigrationChangeTableUniqueConstraints(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableUniqueConstraint(value, table, validation, fieldName, "t.unique_constraint"));
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableUniqueConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableUniqueConstraint(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String, command:String):String {
		return railsMigrationChangeTableUniqueConstraintInfo(expr, table, validation, fieldName, command).line;
	}

	static function railsMigrationChangeTableUniqueConstraintInfo(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String, command:String):{
		name:String,
		line:String
	} {
		var columnsExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							columnsExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable " + fieldName + " option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName entries must be object literals.', expr.pos);
		}
		if (columnsExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires columns.', expr.pos);
			return {name: "invalid", line: command + " [:invalid]"};
		}
		if (optionsExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires options.', expr.pos);
			return {name: "invalid", line: command + " [:invalid]"};
		}
		var columns = railsMigrationSymbolArrayArg(columnsExpr, "ChangeTable " + fieldName + " columns");
		for (columnName in columns) {
			railsMigrationValidateColumn(validation, table, columnName, "ChangeTable " + fieldName + " column", columnsExpr);
		}
		var info = railsMigrationUniqueConstraintDslInfo(optionsExpr);
		return {
			name: info.name,
			line: command + " [" + [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(info.options)
		};
	}

	static function railsMigrationChangeTableGuardedUniqueConstraints(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String, guard:String, command:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					var item = railsMigrationChangeTableUniqueConstraintInfo(value, table, validation, fieldName, command);
					out.push(RailsMigrationSyntax.constraintGuard(guard, "unique", table, quoteRubyStringForCode(item.name)));
					out.push("  " + item.line);
					out.push("end");
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableUniqueConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableExclusionConstraints(expr:TypedExpr, fieldName:String, command:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableExclusionConstraint(value, fieldName, command));
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableExclusionConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableExclusionConstraint(expr:TypedExpr, fieldName:String, command:String):String {
		return railsMigrationChangeTableExclusionConstraintInfo(expr, fieldName, command).line;
	}

	static function railsMigrationChangeTableExclusionConstraintInfo(expr:TypedExpr, fieldName:String, command:String):{name:String, line:String} {
		var expressionExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "expression":
							expressionExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable " + fieldName + " option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName entries must be object literals.', expr.pos);
		}
		if (expressionExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires expression.', expr.pos);
			return {name: "invalid", line: command + " \"\""};
		}
		if (optionsExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires options.', expr.pos);
			return {name: "invalid", line: command + " \"\""};
		}
		var expression = typedStringLiteral(expressionExpr);
		if (expression == null || expression == "") {
			Context.error('@:railsMigration ChangeTable $fieldName expression must be a non-empty literal string.', expressionExpr.pos);
		}
		var info = railsMigrationExclusionConstraintDslInfo(optionsExpr);
		return {name: info.name,
			line: command
			+ " "
			+ quoteRubyStringForCode(expression == null ? "" : expression)
			+ railsMigrationOptionSuffix(info.options)};
	}

	static function railsMigrationChangeTableGuardedExclusionConstraints(expr:TypedExpr, table:String, fieldName:String, guard:String,
			command:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					var item = railsMigrationChangeTableExclusionConstraintInfo(value, fieldName, command);
					out.push(RailsMigrationSyntax.constraintGuard(guard, "exclusion", table, quoteRubyStringForCode(item.name)));
					out.push("  " + item.line);
					out.push("end");
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableExclusionConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveCheckConstraints(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveCheckConstraint(value));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeCheckConstraints must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeCheckConstraints must be an Array<ChangeTableRemoveCheckConstraint> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveCheckConstraint(expr:TypedExpr):String {
		var nameExpr:Null<TypedExpr> = null;
		var options:Array<String> = [];
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "ifExists":
							if (typedBoolLiteral(field.expr, "ChangeTable removeCheckConstraints ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error("@:railsMigration unknown ChangeTable removeCheckConstraints option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeCheckConstraints entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable removeCheckConstraints entry requires name.", expr.pos);
			return "t.remove_check_constraint name: \"invalid\"";
		}
		var name = railsMigrationSafeIdentifier(nameExpr, "ChangeTable removeCheckConstraints name");
		return "t.remove_check_constraint name: " + quoteRubyStringForCode(name) + railsMigrationOptionSuffix(options);
	}

	static function railsMigrationChangeTableRemoveColumns(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out = out.concat(railsMigrationChangeTableRemoveColumnsItem(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeColumns must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeColumns must be an Array<ChangeTableRemoveColumns> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveColumnsItem(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		var columnsExpr:Null<TypedExpr> = null;
		var columnExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							columnsExpr = field.expr;
						case "column":
							columnExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable removeColumns option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeColumns entries must be object literals.", expr.pos);
		}
		if (columnsExpr == null) {
			Context.error("@:railsMigration ChangeTable removeColumns entry requires columns.", expr.pos);
			return [];
		}
		if (columnExpr == null) {
			Context.error("@:railsMigration ChangeTable removeColumns entry requires column.", expr.pos);
			return [];
		}
		var columns = railsMigrationSymbolArrayArg(columnsExpr, "ChangeTable removeColumns columns");
		for (columnName in columns) {
			railsMigrationValidateColumn(validation, table, columnName, "ChangeTable removeColumns column", columnsExpr);
		}
		var column = railsMigrationColumnDsl(columnExpr, "ChangeTable removeColumns column");
		return [
			"t.remove " + [for (columnName in columns) ":" + columnName].join(", ") +
				railsMigrationOptionSuffix(["type: :" + column.type].concat(column.options))
		];
	}

	static function railsMigrationChangeTableRemoveForeignKeys(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveForeignKey(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeForeignKeys must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeForeignKeys must be an Array<ChangeTableRemoveForeignKey> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveForeignKey(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var toTableExpr:Null<TypedExpr> = null;
		var options:Array<String> = [];
		var hasSelector = false;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "toTable":
							toTableExpr = field.expr;
							hasSelector = true;
						case "column":
							var column = railsMigrationSymbolArg(field.expr, "ChangeTable removeForeignKeys column");
							railsMigrationValidateColumn(validation, table, column, "ChangeTable removeForeignKeys column", field.expr);
							options.push("column: :" + column);
							hasSelector = true;
						case "name":
							options.push("name: " + quoteRubyStringForCode(railsMigrationSafeIdentifier(field.expr, "ChangeTable removeForeignKeys name")));
							hasSelector = true;
						case _:
							Context.error("@:railsMigration unknown ChangeTable removeForeignKeys option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeForeignKeys entries must be object literals.", expr.pos);
		}
		if (!hasSelector) {
			Context.error("@:railsMigration ChangeTable removeForeignKeys entry requires toTable, column, or name.", expr.pos);
			return "t.remove_foreign_key :invalid";
		}
		var line = "t.remove_foreign_key";
		if (toTableExpr != null) {
			var toTable = railsMigrationSymbolArg(toTableExpr, "ChangeTable removeForeignKeys toTable");
			railsMigrationValidateTable(validation, toTable, "ChangeTable removeForeignKeys toTable", toTableExpr);
			line += " :" + toTable;
		}
		return line + railsMigrationOptionSuffix(options);
	}

	static function railsMigrationChangeTableRemoveUniqueConstraints(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableUniqueConstraint(value, table, validation, "removeUniqueConstraints", "t.remove_unique_constraint"));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeUniqueConstraints must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeUniqueConstraints must be an Array<ChangeTableUniqueConstraint> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveReferences(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveReference(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeReferences must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeReferences must be an Array<ChangeTableRemoveReference> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveReference(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error("@:railsMigration unknown ChangeTable removeReferences option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeReferences entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable removeReferences entry requires name.", expr.pos);
			return "t.remove_references :invalid";
		}
		if (optionsExpr == null) {
			Context.error("@:railsMigration ChangeTable removeReferences entry requires options.", expr.pos);
			return "t.remove_references :invalid";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable removeReferences name");
		railsMigrationValidateColumn(validation, table, name + "_id", "ChangeTable removeReferences column", nameExpr);
		var options = railsMigrationReferenceDslOptions(optionsExpr);
		return "t.remove_references :" + name + railsMigrationOptionSuffix(options);
	}

	static function railsMigrationChangeTableRemoveIndexes(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):Array<Array<String>> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<Array<String>> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveIndex(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeIndexes must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeIndexes must be an Array<ChangeTableRemoveIndex> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveIndex(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		var columnsExpr:Null<TypedExpr> = null;
		var options:Array<String> = [];
		var ifExists = false;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							columnsExpr = field.expr;
						case "name":
							options.push("name: " + quoteRubyStringForCode(railsMigrationSafeIdentifier(field.expr, "ChangeTable removeIndexes name")));
						case "ifExists":
							if (typedBoolLiteral(field.expr, "ChangeTable removeIndexes ifExists")) {
								ifExists = true;
							}
						case "algorithm":
							options.push("algorithm: :" + railsMigrationMysqlDdlAlgorithm(field.expr, "ChangeTable removeIndexes algorithm"));
						case "lock":
							options.push("lock: :" + railsMigrationIndexLock(field.expr, "ChangeTable removeIndexes lock"));
						case _:
							Context.error("@:railsMigration unknown ChangeTable removeIndexes option " + field.name + ".", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeIndexes entries must be object literals.", expr.pos);
		}
		if (columnsExpr == null) {
			Context.error("@:railsMigration ChangeTable removeIndexes entry requires columns.", expr.pos);
			return ["t.remove_index :invalid"];
		}
		var columns = railsMigrationSymbolArrayArg(columnsExpr, "ChangeTable removeIndexes columns");
		for (columnName in columns) {
			railsMigrationValidateColumn(validation, table, columnName, "ChangeTable removeIndexes column", columnsExpr);
		}
		var guardOptions = [
			for (option in options)
				if (!StringTools.startsWith(option, "algorithm: ") && !StringTools.startsWith(option, "lock: ")) option
		];
		var guard = columns.length == 1 ? "t.index_exists?(:" + columns[0] + railsMigrationOptionSuffix(guardOptions) + ")" : "t.index_exists?(["
			+ [for (column in columns) ":" + column].join(", ")
				+ "]"
				+ railsMigrationOptionSuffix(guardOptions)
				+ ")";
		var command = columns.length == 1 ? "t.remove_index :" + columns[0] + railsMigrationOptionSuffix(options) : "t.remove_index column: ["
			+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options);
		if (ifExists) {
			return ["if " + guard, "  " + command, "end"];
		}
		return [command];
	}

	static function railsMigrationPrimaryKeyType(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				switch (field.name) {
					case "BigIntPrimaryKey": "bigint";
					case "IntegerPrimaryKey": "integer";
					case "UuidPrimaryKey": "uuid";
					case "StringPrimaryKey": "string";
					case _:
						Context.error("@:railsMigration unsupported PrimaryKeyType " + field.name + " for " + label + ".", expr.pos);
						"bigint";
				}
			case _:
				Context.error('@:railsMigration $label expects a PrimaryKeyType enum value.', expr.pos);
				"bigint";
		}
	}

	static function railsMigrationCreateTableItems(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out = out.concat(railsMigrationCreateTableItem(value, table, validation));
				}
				out;
			case _:
				Context.error("@:railsMigration CreateTable columns must be an Array<CreateTableItem> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationCreateTableItem(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				switch (field.name) {
					case "Column" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "CreateTable Column name");
						var column = railsMigrationColumnDsl(args[1]);
						railsMigrationRegisterColumn(validation, table, name);
						["t." + column.type + " :" + name + railsMigrationOptionSuffix(column.options)];
					case "Reference" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "CreateTable Reference name");
						railsMigrationValidateReference(validation, table, name, args[1]);
						railsMigrationRegisterColumn(validation, table, name + "_id");
						[
							"t.references :" + name + railsMigrationOptionSuffix(railsMigrationReferenceDslOptions(args[1]))
						];
					case "Index" if (args.length == 2):
						var columns = railsMigrationSymbolArrayArg(args[0], "CreateTable Index columns");
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "CreateTable Index column", args[0]);
						}
						var options = railsMigrationIndexDslOptions(args[1], table, validation, false);
						[
							"t.index [" + [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)
						];
					case _:
						Context.error("@:railsMigration unsupported CreateTableItem " + field.name + ".", expr.pos);
						["# unsupported RailsHx create table item"];
				}
			case _:
				Context.error("@:railsMigration CreateTable columns must contain CreateTableItem enum values.", expr.pos);
				["# invalid RailsHx create table item"];
		}
	}

	static function railsMigrationChangeTableItems(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out = out.concat(railsMigrationChangeTableItem(value, table, validation));
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable columns must be an Array<CreateTableItem> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableItem(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				switch (field.name) {
					case "Column" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "ChangeTable Column name");
						var column = railsMigrationColumnDsl(args[1]);
						railsMigrationRegisterColumn(validation, table, name);
						["t." + column.type + " :" + name + railsMigrationOptionSuffix(column.options)];
					case "Reference" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "ChangeTable Reference name");
						railsMigrationValidateReference(validation, table, name, args[1]);
						railsMigrationRegisterColumn(validation, table, name + "_id");
						[
							"t.references :" + name + railsMigrationOptionSuffix(railsMigrationReferenceDslOptions(args[1]))
						];
					case "Index" if (args.length == 2):
						var columns = railsMigrationSymbolArrayArg(args[0], "ChangeTable Index columns");
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "ChangeTable Index column", args[0]);
						}
						var info = railsMigrationIndexDslInfo(args[1], table, validation, false);
						var commandOptions = [for (option in info.options) if (option != "if_not_exists: true") option];
						var columnArg = "[" + [for (column in columns) ":" + column].join(", ") + "]";
						var command = "t.index " + columnArg + railsMigrationOptionSuffix(commandOptions);
						if (info.ifNotExists) {
							var guard = info.name != null ? "t.index_exists?(name: " + quoteRubyStringForCode(info.name) + ")" : "t.index_exists?("
								+ columnArg
								+ ")";
								["unless " + guard, "  " + command, "end"];
						} else {
							[command];
						}
					case _:
						Context.error("@:railsMigration unsupported ChangeTable columns item " + field.name + ".", expr.pos);
						["# unsupported RailsHx change table item"];
				}
			case _:
				Context.error("@:railsMigration ChangeTable columns must contain CreateTableItem enum values.", expr.pos);
				["# invalid RailsHx change table item"];
		}
	}

	static function railsMigrationUnsafeSqlOperation(label:String, upExpr:TypedExpr, downExpr:TypedExpr, callExpr:TypedExpr):RailsMigrationOperationInfo {
		var up = typedStringLiteral(upExpr);
		var down = typedStringLiteral(downExpr);
		if (up == null || up == "" || down == null || down == "") {
			Context.error(RailsDiagnosticText.migrationSqlNotLiteral(label), callExpr.pos);
		}
		return railsMigrationOperation([
			"reversible do |dir|",
			"  dir.up do",
			"    execute " + quoteRubyStringForCode(up == null ? "" : up),
			"  end",
			"  dir.down do",
			"    execute " + quoteRubyStringForCode(down == null ? "" : down),
			"  end",
			"end"
		]);
	}

	/** Collects a table that no model or external-table entry declares. **/
	static function railsMigrationValidateTable(validation:Null<RailsMigrationValidationContext>, table:String, label:String, expr:TypedExpr):Void {
		if (validation != null && !validation.columnsByTable.exists(table) && !validation.externalTables.exists(table)) {
			validation.unknownNames.push({table: table,
				column: null,
				message: "@:railsMigration "
				+ label
				+ " references unknown table \""
				+ table
				+ "\". Add the model to knownModels/models or list the Rails-owned table in externalTables.",
				pos: expr.pos,
				isKey: false
			});
		}
	}

	/** Collects a column that the known model of the table does not have. **/
	static function railsMigrationValidateColumn(validation:Null<RailsMigrationValidationContext>, table:String, column:String, label:String,
			expr:TypedExpr):Void {
		if (validation == null || validation.externalTables.exists(table)) {
			return;
		}
		var columns = validation.columnsByTable.get(table);
		if (columns != null && !columns.exists(column)) {
			// Releases before the `foreignKey` fix took `user_id` to be the column of each association `user`.
			var key = Lambda.find(validation.keysByTable.get(table) ?? [], key -> key.association + "_id" == column);
			validation.unknownNames.push({table: table,
				column: column,
				message: "@:railsMigration "
				+ label
				+ " references unknown column \""
				+ column
				+ "\" on table \""
				+ table
				+ (key == null ? "\". Add/update known model metadata or list the table in externalTables if Rails owns it." : "\". The key of the association "
					+ key.association
					+ " is the column \""
					+ key.column
					+ "\"."),
				pos: expr.pos,
				isKey: key != null
			});
		}
	}

	/** Collects an `AddForeignKey` without `column` when Rails derives a column that the known model does not have. **/
	static function railsMigrationValidateDerivedColumn(validation:Null<RailsMigrationValidationContext>, fromTable:String, toTable:String,
			expr:TypedExpr):Void {
		if (validation == null
			|| validation.externalTables.exists(fromTable)
			|| RailsMigrationSchemaReplay.objectField(expr, "column") != null) {
			return;
		}
		var columns = validation.columnsByTable.get(fromTable);
		var derived = RailsMigrationModelKeys.derivedColumn(toTable);
		if (columns == null || columns.exists(derived)) {
			return;
		}
		var key = Lambda.find(validation.keysByTable.get(fromTable) ?? [], key -> key.referencedTable == toTable);
		validation.unknownNames.push({table: fromTable,
			column: derived,
			message: "@:railsMigration AddForeignKey from \""
			+ fromTable
			+ "\" to \""
			+ toTable
			+ "\" has no column option, so Rails uses the column \""
			+ derived
			+ "\", which \""
			+ fromTable
			+ "\" does not have. Name the key column"
			+ (key == null ? "." : ": column: \"" + key.column + "\"."),
			pos: expr.pos,
			isKey: true
		});
	}

	/**
		Collects a `Reference` with a foreign key and without
		`foreignKeyToTable` when Rails derives another table than the association
		of the known model has.
	**/
	static function railsMigrationValidateReference(validation:Null<RailsMigrationValidationContext>, table:String, name:String, options:TypedExpr):Void {
		if (validation == null
			|| !RailsMigrationForeignKeyLedger.hasForeignKey(options)
			|| RailsMigrationSchemaReplay.objectField(options, "foreignKeyToTable") != null) {
			return;
		}
		var derived = RailsMigrationModelKeys.derivedTable(name);
		var key = Lambda.find(validation.keysByTable.get(table) ?? [], key -> key.column == name + "_id");
		if (key == null || key.referencedTable == derived || validation.modelKeys.removesKey(table, key.column, derived)) {
			return;
		}
		validation.unknownNames.push({table: derived,
			column: null,
			message: "@:railsMigration Reference \""
			+ name
			+ "\" of table \""
			+ table
			+ "\" makes a foreign key to \""
			+ derived
			+ "\", which Rails derives from the name, but the association "
			+ key.association
			+ " leads to \""
			+ key.referencedTable
			+ "\". Add foreignKeyToTable: \""
			+ key.referencedTable
			+ "\". If this migration has run, keep it, and in a new migration remove the foreign key to \""
			+ derived
			+ "\" and add one to \""
			+ key.referencedTable
			+ "\".",
			pos: options.pos,
			isKey: true
		});
	}

	/** Rejects a new column that a model snapshot of this same migration already creates. **/
	static function railsMigrationValidateNewColumn(validation:Null<RailsMigrationValidationContext>, table:String, column:String, label:String,
			expr:TypedExpr):Void {
		if (validation == null || validation.externalTables.exists(table)) {
			return;
		}
		var snapshotColumns = validation.snapshotColumnsByTable.get(table);
		if (snapshotColumns != null && snapshotColumns.exists(column)) {
			Context.error("@:railsMigration "
				+ label
				+ " references column \""
				+ column
				+ "\" already emitted by this migration snapshot on table \""
				+ table
				+ "\". Use ChangeColumn for existing same-snapshot columns.",
				expr.pos);
		}
	}

	/** Makes a column that an operation adds known to the later operations. **/
	static function railsMigrationRegisterColumn(validation:Null<RailsMigrationValidationContext>, table:String, column:String):Void {
		if (validation == null || validation.externalTables.exists(table)) {
			return;
		}
		var columns = validation.columnsByTable.get(table);
		if (columns == null) {
			columns = [];
			validation.columnsByTable.set(table, columns);
		}
		if (columns != null) {
			columns.set(column, true);
		}
		var snapshotColumns = validation.snapshotColumnsByTable.get(table);
		if (snapshotColumns == null) {
			snapshotColumns = [];
			validation.snapshotColumnsByTable.set(table, snapshotColumns);
		}
		if (snapshotColumns != null) {
			snapshotColumns.set(column, true);
		}
	}

	static function railsMigrationOperation(lines:Array<String>, ?foreignKeys:Array<RailsMigrationForeignKeyRef>):RailsMigrationOperationInfo {
		return {lines: lines, foreignKeys: foreignKeys == null ? [] : foreignKeys};
	}

	/** Wraps lines in `reversible do |dir| dir.up ... end`, so that rollback does not run them. **/
	static function railsMigrationUpOnlyOperation(lines:Array<String>, ?foreignKeys:Array<RailsMigrationForeignKeyRef>):RailsMigrationOperationInfo {
		var out = ["reversible do |dir|", "  dir.up do"];
		for (line in lines) {
			out.push("    " + line);
		}
		out.push("  end");
		out.push("end");
		return railsMigrationOperation(out, foreignKeys);
	}

	/** An operation without an automatic rollback: up-only, unless an explicit `Reversible` gives its direction. **/
	static function railsMigrationValidationOperation(lines:Array<String>, inExplicitReversible:Bool,
			?foreignKeys:Array<RailsMigrationForeignKeyRef>):RailsMigrationOperationInfo {
		return inExplicitReversible ? railsMigrationOperation(lines, foreignKeys) : railsMigrationUpOnlyOperation(lines, foreignKeys);
	}

	static function railsMigrationReversibleOperation(upExpr:TypedExpr, downExpr:TypedExpr, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool):RailsMigrationOperationInfo {
		var up = railsMigrationOperationArray(upExpr, "@:railsMigration Reversible up", true, validation, allowConcurrentIndexes);
		var down = railsMigrationOperationArray(downExpr, "@:railsMigration Reversible down", true, validation, allowConcurrentIndexes, true);
		return RailsMigrationSyntax.reversible(up, down);
	}

	/**
		Reads one `MigrationColumn` value.

		`changing` is true when the options change an existing column. Rails then
		keeps a rule that the call leaves out: PostgreSQL and MySQL keep `NOT
		NULL`. An explicit `nullable: true` must reach the call in that case. In a
		new column it is the Rails default and stays out of the Ruby.
	**/
	static function railsMigrationColumnDsl(expr:TypedExpr, ?label:String = "AddColumn", ?changing:Bool = false):{type:String, options:Array<String>} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args) if (args.length == 1):
				var type = RailsMigrationDefaults.columnType(field.name);
				if (type == null) {
					Context.error("@:railsMigration unsupported MigrationColumn " + field.name + ".", expr.pos);
					type = "string";
				}
				{type: type, options: railsMigrationColumnDslOptions(args[0], type, changing)};
			case _:
				Context.error("@:railsMigration " + label + " expects a MigrationColumn enum value.", expr.pos);
				{type: "string", options: []};
		}
	}

	static function railsMigrationColumnDslOptions(expr:TypedExpr, type:String, changing:Bool):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "nullable":
							var value = typedBoolLiteral(field.expr, "MigrationColumn nullable");
							if (!value) {
								options.push("null: false");
							} else if (changing) {
								options.push("null: true");
							}
						case "defaultValue":
							var text = typedStringLiteral(field.expr);
							options.push("default: "
								+ (text == null ? typedMigrationLiteralCode(field.expr) : railsMigrationColumnDefaultCode(text, type, field.expr.pos)));
						case "defaultSql":
							RailsMigrationDefaults.requireOneDefault(fields, field.expr.pos);
							options.push("default: " + RailsMigrationDefaults.sqlCode(field.expr, "MigrationColumn defaultSql"));
						case "limit":
							options.push("limit: " + typedPositiveIntLiteral(field.expr, "MigrationColumn limit"));
						case "precision":
							options.push("precision: " + typedPositiveIntLiteral(field.expr, "MigrationColumn precision"));
						case "scale":
							options.push("scale: " + typedNonNegativeIntLiteral(field.expr, "MigrationColumn scale"));
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "MigrationColumn comment")));
						case _:
							Context.error("@:railsMigration unknown MigrationColumn option " + field.name + ".", field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration MigrationColumn options must be an object literal.", expr.pos);
				[];
		}
	}

	/**
		Ruby source of a text default.

		Two column types need more than the literal. Rails encodes the default of
		a JSON column, so the text `{}` would become the JSON string `"{}"`: the
		text of an object or array is passed as that value. Rails replaces a date
		or time default that it cannot read with NULL, so that text is an error.
	**/
	static function railsMigrationColumnDefaultCode(text:String, type:String, pos:Position, ofModel:Bool = false):String {
		switch (type) {
			case "json" | "jsonb" if (RailsMigrationSafety.isJsonObjectOrArray(text)):
				return RailsMigrationSyntax.jsonDefault(text, quoteRubyStringForCode(text));
			case "date" | "datetime" | "time":
				RailsMigrationSafety.requireDateDefault(text, type, pos, ofModel);
			case _:
		}
		return quoteRubyStringForCode(text);
	}

	static function railsMigrationMysqlDdlOptions(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "algorithm":
							options.push("algorithm: :" + railsMigrationMysqlDdlAlgorithm(field.expr, label + " algorithm"));
						case "lock":
							options.push("lock: :" + railsMigrationIndexLock(field.expr, label + " lock"));
						case _:
							Context.error("@:railsMigration unknown " + label + " option " + field.name + ".", field.expr.pos);
					}
				}
				options;
			case _:
				Context.error('@:railsMigration $label must be an object literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationMysqlDdlAlgorithm(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationMysqlDdlAlgorithmName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationMysqlDdlAlgorithmName(field.name, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be a MysqlDdlAlgorithm enum value.", expr.pos);
				"default";
		}
	}

	static function railsMigrationMysqlDdlAlgorithmName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "DdlDefault": "default";
			case "DdlCopy": "copy";
			case "DdlInplace": "inplace";
			case "DdlInstant": "instant";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"default";
		}
	}

	static function railsMigrationIndexDslOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>,
			?allowConcurrentIndexes:Bool = false):Array<String> {
		return railsMigrationIndexDslInfo(expr, table, validation, allowConcurrentIndexes).options;
	}

	static function railsMigrationIndexDslInfo(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>,
			?allowConcurrentIndexes:Bool = false):{
		options:Array<String>,
		name:Null<String>,
		ifNotExists:Bool
	} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var name:Null<String> = null;
				var ifNotExists = false;
				var hasLengthOption = false;
				var hasOpclassOption = false;
				for (field in fields) {
					switch (field.name) {
						case "unique":
							if (typedBoolLiteral(field.expr, "MigrationIndex unique")) {
								options.push("unique: true");
							}
						case "name":
							name = railsMigrationSafeIdentifier(field.expr, "MigrationIndex name");
							options.push("name: " + quoteRubyStringForCode(name));
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "MigrationIndex ifNotExists")) {
								ifNotExists = true;
								options.push("if_not_exists: true");
							}
						case "usingMethod":
							options.push("using: :" + railsMigrationSafeIdentifier(field.expr, "MigrationIndex usingMethod"));
						case "indexType":
							options.push("type: :" + railsMigrationSafeIdentifier(field.expr, "MigrationIndex indexType"));
						case "indexAlgorithm":
							options.push("algorithm: :" + railsMigrationIndexAlgorithm(field.expr, "MigrationIndex indexAlgorithm", allowConcurrentIndexes));
						case "indexLock":
							options.push("lock: :" + railsMigrationIndexLock(field.expr, "MigrationIndex indexLock"));
						case "length":
							if (hasLengthOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine length and lengths.", field.expr.pos);
							}
							hasLengthOption = true;
							options.push("length: " + typedPositiveIntLiteral(field.expr, "MigrationIndex length"));
						case "lengths":
							if (hasLengthOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine length and lengths.", field.expr.pos);
							}
							hasLengthOption = true;
							options.push("length: {" + railsMigrationIndexLengthOptions(field.expr, table, validation).join(", ") + "}");
						case "opclass":
							if (hasOpclassOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine opclass and opclasses.", field.expr.pos);
							}
							hasOpclassOption = true;
							options.push("opclass: :" + railsMigrationSafeIdentifier(field.expr, "MigrationIndex opclass"));
						case "opclasses":
							if (hasOpclassOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine opclass and opclasses.", field.expr.pos);
							}
							hasOpclassOption = true;
							options.push("opclass: {" + railsMigrationIndexOpclassOptions(field.expr, table, validation).join(", ") + "}");
						case "orders":
							options.push("order: {" + railsMigrationIndexOrderOptions(field.expr, table, validation).join(", ") + "}");
						case "includeColumns":
							var columns = railsMigrationSymbolArrayArg(field.expr, "MigrationIndex includeColumns");
							if (table != null) {
								for (columnName in columns) {
									railsMigrationValidateColumn(validation, table, columnName, "MigrationIndex includeColumns column", field.expr);
								}
							}
							options.push("include: [" + [for (column in columns) ":" + column].join(", ") + "]");
						case "nullsNotDistinct":
							if (typedBoolLiteral(field.expr, "MigrationIndex nullsNotDistinct")) {
								options.push("nulls_not_distinct: true");
							}
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "MigrationIndex comment")));
						case _:
							Context.error("@:railsMigration unknown MigrationIndex option " + field.name + ".", field.expr.pos);
					}
				}
				{options: options, name: name, ifNotExists: ifNotExists};
			case _:
				Context.error("@:railsMigration AddIndex options must be an object literal.", expr.pos);
				{options: [], name: null, ifNotExists: false};
		}
	}

	static function railsMigrationIndexAlgorithm(expr:TypedExpr, label:String, allowConcurrentIndexes:Bool):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationIndexAlgorithmName(field.name, label, expr, allowConcurrentIndexes);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationIndexAlgorithmName(field.name, label, expr, allowConcurrentIndexes);
			case _:
				Context.error("@:railsMigration " + label + " must be an IndexAlgorithm enum value.", expr.pos);
				"inplace";
		}
	}

	static function railsMigrationIndexAlgorithmName(name:String, label:String, expr:TypedExpr, allowConcurrentIndexes:Bool):String {
		return switch (name) {
			case "Inplace": "inplace";
			case "Concurrently":
				if (!allowConcurrentIndexes) {
					Context.error("@:railsMigration IndexAlgorithm.Concurrently requires @:railsMigration disableDdlTransaction: true and a standalone index operation.",
						expr.pos);
				}
				"concurrently";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"inplace";
		}
	}

	static function railsMigrationIndexLock(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationIndexLockName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationIndexLockName(field.name, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be an IndexLock enum value.", expr.pos);
				"none";
		}
	}

	static function railsMigrationIndexLockName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Default": "default";
			case "None": "none";
			case "Shared": "shared";
			case "Exclusive": "exclusive";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"none";
		}
	}

	static function railsMigrationIndexOpclassOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("@:railsMigration MigrationIndex opclasses must not be empty.", expr.pos);
				}
				[for (value in values) railsMigrationIndexOpclassOption(value, table, validation)];
			case _:
				Context.error("@:railsMigration MigrationIndex opclasses must be an Array<IndexOpclass> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationIndexOpclassOption(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var column:Null<String> = null;
				var opclass:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "column":
							column = railsMigrationSymbolArg(field.expr, "MigrationIndex opclass column");
							if (table != null && column != null) {
								railsMigrationValidateColumn(validation, table, column, "MigrationIndex opclass column", field.expr);
							}
						case "opclass":
							opclass = railsMigrationSafeIdentifier(field.expr, "MigrationIndex opclass value");
						case _:
							Context.error("@:railsMigration unknown MigrationIndex opclass option " + field.name + ".", field.expr.pos);
					}
				}
				if (column == null) {
					Context.error("@:railsMigration MigrationIndex opclass must include a literal column.", expr.pos);
				}
				if (opclass == null) {
					Context.error("@:railsMigration MigrationIndex opclass must include a literal opclass.", expr.pos);
				}
				(column == null ? "invalid" : column) + ": :" + (opclass == null ? "invalid" : opclass);
			case _:
				Context.error("@:railsMigration MigrationIndex opclasses must contain object literals.", expr.pos);
				"invalid: :invalid";
		}
	}

	static function railsMigrationIndexLengthOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("@:railsMigration MigrationIndex lengths must not be empty.", expr.pos);
				}
				[for (value in values) railsMigrationIndexLengthOption(value, table, validation)];
			case _:
				Context.error("@:railsMigration MigrationIndex lengths must be an Array<IndexLength> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationIndexLengthOption(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var column:Null<String> = null;
				var length:Null<Int> = null;
				for (field in fields) {
					switch (field.name) {
						case "column":
							column = railsMigrationSymbolArg(field.expr, "MigrationIndex length column");
							if (table != null && column != null) {
								railsMigrationValidateColumn(validation, table, column, "MigrationIndex length column", field.expr);
							}
						case "length":
							length = typedPositiveIntLiteral(field.expr, "MigrationIndex length value");
						case _:
							Context.error("@:railsMigration unknown MigrationIndex length option " + field.name + ".", field.expr.pos);
					}
				}
				if (column == null) {
					Context.error("@:railsMigration MigrationIndex length must include a literal column.", expr.pos);
				}
				if (length == null) {
					Context.error("@:railsMigration MigrationIndex length must include a positive length.", expr.pos);
				}
				(column == null ? "invalid" : column) + ": " + (length == null ? "1" : Std.string(length));
			case _:
				Context.error("@:railsMigration MigrationIndex lengths must contain object literals.", expr.pos);
				"invalid: 1";
		}
	}

	static function railsMigrationIndexOrderOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("@:railsMigration MigrationIndex orders must not be empty.", expr.pos);
				}
				[for (value in values) railsMigrationIndexOrderOption(value, table, validation)];
			case _:
				Context.error("@:railsMigration MigrationIndex orders must be an Array<IndexOrder> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationIndexOrderOption(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var column:Null<String> = null;
				var direction:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "column":
							column = railsMigrationSymbolArg(field.expr, "MigrationIndex order column");
							if (table != null && column != null) {
								railsMigrationValidateColumn(validation, table, column, "MigrationIndex order column", field.expr);
							}
						case "direction":
							direction = railsMigrationIndexOrderDirection(field.expr, "MigrationIndex order direction");
						case _:
							Context.error("@:railsMigration unknown MigrationIndex order option " + field.name + ".", field.expr.pos);
					}
				}
				if (column == null) {
					Context.error("@:railsMigration MigrationIndex order must include a literal column.", expr.pos);
				}
				if (direction == null) {
					Context.error("@:railsMigration MigrationIndex order must include a direction.", expr.pos);
				}
				(column == null ? "invalid" : column) + ": :" + (direction == null ? "asc" : direction);
			case _:
				Context.error("@:railsMigration MigrationIndex orders must contain object literals.", expr.pos);
				"invalid: :asc";
		}
	}

	static function railsMigrationIndexOrderDirection(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationIndexOrderDirectionName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationIndexOrderDirectionName(field.name, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be an IndexOrderDirection enum value.", expr.pos);
				"asc";
		}
	}

	static function railsMigrationIndexOrderDirectionName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Asc": "asc";
			case "Desc": "desc";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"asc";
		}
	}

	static function railsMigrationReferenceDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var foreignKey = false;
				var foreignKeyName:Null<String> = null;
				var foreignKeyOptions:Array<String> = [];
				var indexEnabled:Null<Bool> = null;
				var indexName:Null<String> = null;
				var indexUnique = false;
				var polymorphic = false;
				for (field in fields) {
					switch (field.name) {
						case "nullable":
							if (!typedBoolLiteral(field.expr, "Reference nullable")) {
								options.push("null: false");
							}
						case "type":
							options.push("type: :" + railsMigrationPrimaryKeyType(field.expr, "Reference type"));
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "Reference comment")));
						case "foreignKey":
							foreignKey = typedBoolLiteral(field.expr, "Reference foreignKey");
						case "foreignKeyName":
							foreignKeyName = railsMigrationSafeIdentifier(field.expr, "Reference foreignKeyName");
						case "foreignKeyToTable":
							foreignKeyOptions.push("to_table: :" + railsMigrationSymbolArg(field.expr, "Reference foreignKeyToTable"));
						case "foreignKeyPrimaryKey":
							foreignKeyOptions.push("primary_key: :" + railsMigrationSymbolArg(field.expr, "Reference foreignKeyPrimaryKey"));
						case "foreignKeyOnDelete":
							foreignKeyOptions.push("on_delete: :" + railsMigrationForeignKeyAction(field.expr, "Reference foreignKeyOnDelete"));
						case "foreignKeyOnUpdate":
							foreignKeyOptions.push("on_update: :" + railsMigrationForeignKeyAction(field.expr, "Reference foreignKeyOnUpdate"));
						case "foreignKeyDeferrable":
							foreignKeyOptions.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "Reference foreignKeyDeferrable"));
						case "foreignKeyValidate":
							if (!typedBoolLiteral(field.expr, "Reference foreignKeyValidate")) {
								foreignKeyOptions.push("validate: false");
							}
						case "index":
							indexEnabled = typedBoolLiteral(field.expr, "Reference index");
						case "indexName":
							indexName = railsMigrationSafeIdentifier(field.expr, "Reference indexName");
						case "indexUnique":
							indexUnique = typedBoolLiteral(field.expr, "Reference indexUnique");
						case "polymorphic":
							if (typedBoolLiteral(field.expr, "Reference polymorphic")) {
								polymorphic = true;
								options.push("polymorphic: true");
							}
						case _:
							Context.error("@:railsMigration unknown Reference option " + field.name + ".", field.expr.pos);
					}
				}
				if (indexEnabled == false && (indexName != null || indexUnique)) {
					Context.error("@:railsMigration Reference indexName/indexUnique require index to be enabled.", expr.pos);
				}
				if (polymorphic && (foreignKey || foreignKeyName != null || foreignKeyOptions.length > 0)) {
					Context.error("@:railsMigration Reference cannot combine polymorphic: true with foreign-key options.", expr.pos);
				}
				if (indexName != null || indexUnique) {
					var indexOptions = [];
					if (indexName != null) {
						indexOptions.push("name: " + quoteRubyStringForCode(indexName));
					}
					if (indexUnique) {
						indexOptions.push("unique: true");
					}
					options.push("index: { " + indexOptions.join(", ") + " }");
				} else if (indexEnabled == false) {
					options.push("index: false");
				}
				if (foreignKeyName != null) {
					foreignKeyOptions.unshift("name: " + quoteRubyStringForCode(foreignKeyName));
				}
				if (foreignKeyOptions.length > 0) {
					options.push("foreign_key: { " + foreignKeyOptions.join(", ") + " }");
				} else if (foreignKey) {
					options.push("foreign_key: true");
				}
				options;
			case _:
				Context.error("@:railsMigration Reference options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationCheckConstraintDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var hasName = false;
				for (field in fields) {
					switch (field.name) {
						case "name":
							var name = railsMigrationSafeIdentifier(field.expr, "CheckConstraint name");
							hasName = true;
							options.push("name: " + quoteRubyStringForCode(name));
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "CheckConstraint ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "validate":
							if (!typedBoolLiteral(field.expr, "CheckConstraint validate")) {
								options.push("validate: false");
							}
						case _:
							Context.error("@:railsMigration unknown CheckConstraint option " + field.name + ".", field.expr.pos);
					}
				}
				if (!hasName) {
					Context.error("@:railsMigration CheckConstraint options must include a literal name.", expr.pos);
				}
				options;
			case _:
				Context.error("@:railsMigration CheckConstraint options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationUniqueConstraintDslOptions(expr:TypedExpr):Array<String> {
		return railsMigrationUniqueConstraintDslInfo(expr).options;
	}

	static function railsMigrationUniqueConstraintDslInfo(expr:TypedExpr):{name:String, options:Array<String>} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var name:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "name":
							var constraintName = railsMigrationSafeIdentifier(field.expr, "UniqueConstraint name");
							name = constraintName;
							options.push("name: " + quoteRubyStringForCode(constraintName));
						case "deferrable":
							options.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "UniqueConstraint deferrable"));
						case "nullsNotDistinct":
							if (typedBoolLiteral(field.expr, "UniqueConstraint nullsNotDistinct")) {
								options.push("nulls_not_distinct: true");
							}
						case _:
							Context.error("@:railsMigration unknown UniqueConstraint option " + field.name + ".", field.expr.pos);
					}
				}
				if (name == null) {
					Context.error("@:railsMigration UniqueConstraint options must include a literal name.", expr.pos);
				}
				{name: name == null ? "invalid" : name, options: options};
			case _:
				Context.error("@:railsMigration UniqueConstraint options must be an object literal.", expr.pos);
				{name: "invalid", options: []};
		}
	}

	static function railsMigrationExclusionConstraintDslOptions(expr:TypedExpr):Array<String> {
		return railsMigrationExclusionConstraintDslInfo(expr).options;
	}

	static function railsMigrationExclusionConstraintDslInfo(expr:TypedExpr):{name:String, options:Array<String>} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var name:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "name":
							var constraintName = railsMigrationSafeIdentifier(field.expr, "ExclusionConstraint name");
							name = constraintName;
							options.push("name: " + quoteRubyStringForCode(constraintName));
						case "usingMethod":
							options.push("using: :" + railsMigrationSafeIdentifier(field.expr, "ExclusionConstraint usingMethod"));
						case "where":
							var where = typedStringLiteral(field.expr);
							if (where == null || where == "") {
								Context.error("@:railsMigration ExclusionConstraint where must be a non-empty literal string.", field.expr.pos);
							}
							options.push("where: " + quoteRubyStringForCode(where == null ? "" : where));
						case "deferrable":
							options.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "ExclusionConstraint deferrable"));
						case _:
							Context.error("@:railsMigration unknown ExclusionConstraint option " + field.name + ".", field.expr.pos);
					}
				}
				if (name == null) {
					Context.error("@:railsMigration ExclusionConstraint options must include a literal name.", expr.pos);
				}
				{name: name == null ? "invalid" : name, options: options};
			case _:
				Context.error("@:railsMigration ExclusionConstraint options must be an object literal.", expr.pos);
				{name: "invalid", options: []};
		}
	}

	static function railsMigrationTimestampDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "nullable":
							options.push("null: " + (typedBoolLiteral(field.expr, "Timestamp nullable") ? "true" : "false"));
						case "precision":
							options.push("precision: " + typedPositiveIntLiteral(field.expr, "Timestamp precision"));
						case _:
							Context.error("@:railsMigration unknown Timestamp option " + field.name + ".", field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration Timestamp options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationJoinTableDslOptions(expr:TypedExpr, create:Bool):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var columnOptions:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "tableName":
							options.push("table_name: :" + railsMigrationSafeIdentifier(field.expr, "JoinTable tableName"));
						case "nullable" if (create):
							columnOptions.push("null: " + (typedBoolLiteral(field.expr, "JoinTable nullable") ? "true" : "false"));
						case "type" if (create):
							columnOptions.push("type: :" + railsMigrationPrimaryKeyType(field.expr, "JoinTable type"));
						case "index" if (create):
							columnOptions.push("index: " + (typedBoolLiteral(field.expr, "JoinTable index") ? "true" : "false"));
						case "ifNotExists" if (create):
							if (typedBoolLiteral(field.expr, "JoinTable ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "ifExists" if (!create):
							if (typedBoolLiteral(field.expr, "JoinTable ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error("@:railsMigration unknown " + (create ? "CreateJoinTable" : "DropJoinTable") + " option " + field.name + ".",
								field.expr.pos);
					}
				}
				if (columnOptions.length > 0) {
					options.push("column_options: { " + columnOptions.join(", ") + " }");
				}
				options;
			case _:
				Context.error("@:railsMigration JoinTable options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationSchemaDslOptions(expr:TypedExpr, create:Bool):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "ifNotExists" if (create):
							if (typedBoolLiteral(field.expr, "Schema ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "ifExists" if (!create):
							if (typedBoolLiteral(field.expr, "Schema ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error("@:railsMigration unknown " + (create ? "CreateSchema" : "DropSchema") + " option " + field.name + ".",
								field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration Schema options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationEnumTypeDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "ifExists":
							if (typedBoolLiteral(field.expr, "EnumType ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error("@:railsMigration unknown DropEnum option " + field.name + ".", field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration EnumType options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationEnumValueDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var hasBefore = false;
				var hasAfter = false;
				for (field in fields) {
					switch (field.name) {
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "EnumValue ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "before":
							hasBefore = true;
							options.push("before: " + quoteRubyStringForCode(railsMigrationEnumValueArg(field.expr, "EnumValue before")));
						case "after":
							hasAfter = true;
							options.push("after: " + quoteRubyStringForCode(railsMigrationEnumValueArg(field.expr, "EnumValue after")));
						case _:
							Context.error("@:railsMigration unknown AddEnumValue option " + field.name + ".", field.expr.pos);
					}
				}
				if (hasBefore && hasAfter) {
					Context.error("@:railsMigration AddEnumValue options cannot include both before and after.", expr.pos);
				}
				options;
			case _:
				Context.error("@:railsMigration EnumValue options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationForeignKeyDslOptions(expr:TypedExpr, validation:Null<RailsMigrationValidationContext>, fromTable:String,
			?allowIfNotExists:Bool = true):Array<String> {
		return railsMigrationForeignKeyDslInfo(expr, validation, fromTable, allowIfNotExists).options;
	}

	static function railsMigrationForeignKeyDslInfo(expr:TypedExpr, validation:Null<RailsMigrationValidationContext>, fromTable:String,
			?allowIfNotExists:Bool = true):{
		options:Array<String>,
		ifNotExists:Bool
	} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var ifNotExists = false;
				for (field in fields) {
					switch (field.name) {
						case "column":
							var column = railsMigrationSymbolArg(field.expr, "ForeignKey column");
							railsMigrationValidateColumn(validation, fromTable, column, "ForeignKey column", field.expr);
							options.push("column: :" + column);
						case "name":
							options.push("name: " + quoteRubyStringForCode(railsMigrationSafeIdentifier(field.expr, "ForeignKey name")));
						case "primaryKey":
							options.push("primary_key: :" + railsMigrationSymbolArg(field.expr, "ForeignKey primaryKey"));
						case "onDelete":
							options.push("on_delete: :" + railsMigrationForeignKeyAction(field.expr, "ForeignKey onDelete"));
						case "onUpdate":
							options.push("on_update: :" + railsMigrationForeignKeyAction(field.expr, "ForeignKey onUpdate"));
						case "ifNotExists" if (allowIfNotExists):
							if (typedBoolLiteral(field.expr, "ForeignKey ifNotExists")) {
								ifNotExists = true;
								options.push("if_not_exists: true");
							}
						case "ifNotExists":
							Context.error("@:railsMigration ChangeTable foreignKeys cannot use ifNotExists because Rails table-block foreign_key rejects existence options; use top-level AddForeignKey for idempotent foreign-key creation.",
								field.expr.pos);
						case "validate":
							if (!typedBoolLiteral(field.expr, "ForeignKey validate")) {
								options.push("validate: false");
							}
						case "deferrable":
							options.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "ForeignKey deferrable"));
						case _:
							Context.error("@:railsMigration unknown ForeignKey option " + field.name + ".", field.expr.pos);
					}
				}
				{options: options, ifNotExists: ifNotExists};
			case _:
				Context.error("@:railsMigration AddForeignKey options must be an object literal.", expr.pos);
				{options: [], ifNotExists: false};
		}
	}

	static function railsMigrationForeignKeyAction(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args) if (args.length == 0):
				railsMigrationForeignKeyActionName(field.name, label, expr);
			case TField(_, FEnum(_, field)):
				railsMigrationForeignKeyActionName(field.name, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be a ForeignKeyAction enum value.", expr.pos);
				"restrict";
		}
	}

	static function railsMigrationForeignKeyActionName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Cascade": "cascade";
			case "Nullify": "nullify";
			case "Restrict": "restrict";
			case _:
				Context.error("@:railsMigration unsupported " + label + " action " + name + ".", expr.pos);
				"restrict";
		}
	}

	static function railsMigrationForeignKeyDeferrable(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationForeignKeyDeferrableName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationForeignKeyDeferrableName(field.name, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be a ForeignKeyDeferrable enum value.", expr.pos);
				"deferred";
		}
	}

	static function railsMigrationForeignKeyDeferrableName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Immediate": "immediate";
			case "Deferred": "deferred";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"deferred";
		}
	}

	static function railsMigrationSymbolArg(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "") {
			Context.error("@:railsMigration " + label + " must be a non-empty String literal.", expr.pos);
			return "invalid";
		}
		return RubyNaming.toMethodName(value);
	}

	// Rails index names become generated Ruby identifiers, so keep the Haxe
	// authoring surface literal-only and path-safe before emitting migration code.
	static function railsMigrationSafeIdentifier(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || value.indexOf("/") != -1 || value.indexOf("\\") != -1 || value.indexOf(".") != -1
			|| !~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error("@:railsMigration " + label + " must be a safe Rails identifier such as \"index_todos_on_title\".", expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationExtensionName(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || value.indexOf("..") != -1 || !~/^[a-z][a-z0-9_-]*(\.[a-z][a-z0-9_-]*)*$/.match(value)) {
			Context.error("@:railsMigration "
				+ label
				+ " must be a literal database extension name such as \"pgcrypto\" or \"pg_catalog.plpgsql\".", expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationSchemaName(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || !~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error("@:railsMigration " + label + " must be a literal schema name such as \"reporting\" or \"tenant_alpha\".", expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationEnumTypeName(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || !~/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?$/.match(value)) {
			Context.error("@:railsMigration " + label + " must be a literal enum type name such as \"audit_status\" or \"reporting.audit_status\".", expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationSymbolArrayArg(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationSymbolArg(value, label));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration " + label + " must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration " + label + " must be an Array<String> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationSafeIdentifierArrayArg(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationSafeIdentifier(value, label));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration " + label + " must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration " + label + " must be an Array<String> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationEnumValuesArg(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (valueExpr in values) {
					var value = railsMigrationEnumValueArg(valueExpr, label);
					if (out.indexOf(value) != -1) {
						Context.error("@:railsMigration " + label + " must not contain duplicate enum value \"" + value + "\".", valueExpr.pos);
					} else {
						out.push(value);
					}
				}
				if (out.length == 0) {
					Context.error("@:railsMigration " + label + " must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration " + label + " must be an Array<String> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationEnumValueArg(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || !~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error("@:railsMigration " + label + " must be a literal enum value such as \"draft\" or \"needs_review\".", expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationRubyStringArray(values:Array<String>):String {
		return "[" + [for (value in values) quoteRubyStringForCode(value)].join(", ") + "]";
	}

	/** Ruby source text of a String, Int, Float, or Bool literal option value. **/
	static function typedMigrationLiteralCode(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): quoteRubyStringForCode(value);
			case TConst(TInt(value)): Std.string(value);
			case TConst(TFloat(value)): rubyFloatLiteral(value);
			case TConst(TBool(value)): value ? "true" : "false";
			case _:
				Context.error("@:railsMigration literal option value must be a String, Int, Float, or Bool literal.", expr.pos);
				"nil";
		}
	}

	static function railsMigrationDefaultValue(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationDefaultValueByName(field.name, [], label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				railsMigrationDefaultValueByName(field.name, args, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be a MigrationDefaultValue enum value.", expr.pos);
				"nil";
		}
	}

	static function railsMigrationDefaultValueByName(name:String, args:Array<TypedExpr>, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "StringDefault" if (args.length == 1):
				quoteRubyStringForCode(typedStringDefaultLiteral(args[0], label));
			case "IntDefault" if (args.length == 1):
				Std.string(typedIntLiteral(args[0], label));
			case "FloatDefault" if (args.length == 1):
				typedFloatLiteral(args[0], label);
			case "BoolDefault" if (args.length == 1):
				typedBoolLiteral(args[0], label) ? "true" : "false";
			case "JsonDefault" if (args.length == 1):
				RailsMigrationDefaults.jsonCode(typedStringDefaultLiteral(args[0], label), quoteRubyStringForCode, args[0].pos);
			case "SqlDefault" if (args.length == 1):
				RailsMigrationDefaults.sqlCode(args[0], label);
			case "NullDefault" if (args.length == 0):
				"nil";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"nil";
		}
	}

	static function railsMigrationCommentValue(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationCommentValueByName(field.name, [], label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				railsMigrationCommentValueByName(field.name, args, label, expr);
			case _:
				Context.error("@:railsMigration " + label + " must be a MigrationCommentValue enum value.", expr.pos);
				"nil";
		}
	}

	static function railsMigrationCommentValueByName(name:String, args:Array<TypedExpr>, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "StringComment" if (args.length == 1):
				quoteRubyStringForCode(typedStringDefaultLiteral(args[0], label));
			case "NullComment" if (args.length == 0):
				"nil";
			case _:
				Context.error("@:railsMigration unsupported " + label + " value " + name + ".", expr.pos);
				"nil";
		}
	}

	static function typedStringDefaultLiteral(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null) {
			Context.error("@:railsMigration " + label + " must be a String literal.", expr.pos);
			return "";
		}
		return value;
	}

	static function typedFloatLiteral(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TFloat(value)): rubyFloatLiteral(value);
			case TConst(TInt(value)): Std.string(value);
			case _:
				Context.error("@:railsMigration " + label + " must be a Float literal.", expr.pos);
				"0.0";
		}
	}

	static function typedBoolLiteral(expr:TypedExpr, label:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TBool(value)): value;
			case _:
				Context.error("@:railsMigration " + label + " must be a Bool literal.", expr.pos);
				false;
		}
	}

	static function typedIntLiteral(expr:TypedExpr, label:String):Int {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TInt(value)): value;
			case _:
				Context.error("@:railsMigration " + label + " must be an Int literal.", expr.pos);
				0;
		}
	}

	static function typedPositiveIntLiteral(expr:TypedExpr, label:String):Int {
		var value = typedIntLiteral(expr, label);
		if (value <= 0) {
			Context.error("@:railsMigration " + label + " must be a positive Int literal.", expr.pos);
			return 1;
		}
		return value;
	}

	static function typedNonNegativeIntLiteral(expr:TypedExpr, label:String):Int {
		var value = typedIntLiteral(expr, label);
		if (value < 0) {
			Context.error("@:railsMigration " + label + " must be a non-negative Int literal.", expr.pos);
			return 0;
		}
		return value;
	}

	/** The options of one column of a model snapshot. `pos` is the model field. **/
	static function railsMigrationColumnOptions(info:RailsColumnInfo, pos:Position):Array<String> {
		var options:Array<String> = [];
		if (!info.nullable) {
			options.push("null: false");
		}
		if (info.defaultValue != null) {
			options.push("default: "
				+ (info.defaultText == null ? info.defaultValue : railsMigrationColumnDefaultCode(info.defaultText, info.railsType, pos, true)));
		}
		// Without these, PostgreSQL stores any number of digits and MySQL stores
		// `decimal(10,0)`, which rounds to a whole number. SQLite hides both.
		if (info.precision != null) {
			options.push("precision: " + info.precision);
		}
		if (info.scale != null) {
			options.push("scale: " + info.scale);
		}
		return options;
	}

	static function railsMigrationOptionSuffix(options:Array<String>):String {
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsMigrationCommandOptionSuffix(options:Array<String>):String {
		return options.length == 0 ? "" : " " + options.join(", ");
	}

	/**
		The id and type columns that one `t.references ..., polymorphic: true`
		can write, keyed by column name; `writes` is true for the id column.

		Rails gives both columns the same options and the type of `id`, so a
		`String` key, or two columns with different options, stay plain columns.
	**/
	function railsPolymorphicReferences(model:ClassType, later:RailsLaterAdditions):Map<String, {name:String, writes:Bool}> {
		var out:Map<String, {name:String, writes:Bool}> = [];
		var columns = [
			for (field in model.fields.get())
				if (hasMeta(field.meta, ":railsColumn")) field
		];
		for (field in model.fields.get()) {
			if (!RailsAssociationColumns.isPolymorphic(field)) {
				continue;
			}
			var name = RubyNaming.toMethodName(field.name);
			if (RubyNaming.toMethodName(RailsAssociationColumns.foreignKeyOf(field)) != name + "_id") {
				continue;
			}
			var id = Lambda.find(columns, column -> railsColumnInfoFromField(column).rubyName == name + "_id");
			var type = Lambda.find(columns, column -> railsColumnInfoFromField(column).rubyName == name + "_type");
			if (later.columns.exists(name + "_id") || later.columns.exists(name + "_type")) {
				continue;
			}
			if (id == null || type == null || RailsAssociationColumns.baseTypeName(id.type) != "Int") {
				continue;
			}
			var idOptions = railsMigrationColumnOptions(railsColumnInfoFromField(id), id.pos).join(", ");
			if (idOptions == railsMigrationColumnOptions(railsColumnInfoFromField(type), type.pos).join(", ")) {
				out.set(name + "_id", {name: name, writes: true});
				out.set(name + "_type", {name: name, writes: false});
			}
		}
		return out;
	}

	function railsMigrationIndexes(model:ClassType, hasOwnIndex:String->Bool):Array<String> {
		var lines:Array<String> = [];
		for (field in model.fields.get()) {
			if (!hasMeta(field.meta, ":railsColumn")) {
				continue;
			}
			var info = railsColumnInfoFromField(field);
			if (info.primaryKey || !info.index || hasOwnIndex(info.rubyName)) {
				continue;
			}
			lines.push("t.index :" + info.rubyName + (info.unique ? ", unique: true" : ""));
		}
		return lines;
	}

	static function metadataBoolLiteral(expr:haxe.macro.Expr, label:String):Bool {
		return switch (expr.expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _:
				Context.error('@:railsMigration $label must be a Bool literal.', expr.pos);
				false;
		}
	}

	/** The `models` or `knownModels` paths, each with its place in the file. **/
	static function migrationModelNames(expr:haxe.macro.Expr, label:String):Array<RailsMigrationModelName> {
		var paths = metadataStringArray(expr, label);
		return switch (expr.expr) {
			case EArrayDecl(values): [for (index => path in paths) {path: path, pos: values[index].pos}];
			case _: [];
		}
	}

	static function metadataStringArray(expr:haxe.macro.Expr, label:String):Array<String> {
		return switch (expr.expr) {
			case EArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					var parsed = metadataStringLiteral(value);
					if (parsed == null) {
						Context.error('@:railsMigration $label must be an array of string literals.', value.pos);
					} else {
						out.push(parsed);
					}
				}
				out;
			case _:
				Context.error('@:railsMigration $label must be an array of string literals.', expr.pos);
				[];
		}
	}
}
#end

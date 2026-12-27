package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.arguments;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.arrayItems;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.identifier;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.objectField;
import reflaxe.ruby.rails.RailsMigrationsCompiler.RailsMigrationModelMetadata;

/** The key column of one `@:belongsTo` association that holds the `id` of another table. **/
typedef RailsModelKey = {
	/** The Ruby name of the association, for example `user`. **/
	final association:String;

	/** The column of `foreignKey`, or `<association>_id`. **/
	final column:String;

	final referencedTable:String;

	/** The Rails type of a target `id` that is a `String`, such as `uuid`; null for an integer `id`. **/
	final textIdType:Null<String>;

	/** True when releases before the `foreignKey` fix wrote `t.references :association` for the key. **/
	final wasReference:Bool;
}

/** The Ruby of one key column in a `create_table` block. **/
typedef RailsModelKeyLines = {
	/** The name of the column. **/
	final name:String;

	/** The line that makes the column. **/
	final column:String;

	/** The `t.foreign_key` line of a column that `t.references` cannot name, or null. **/
	final foreignKey:Null<String>;

	/** The `add_foreign_key` statement for a table that the migration creates later, or null. **/
	final afterTables:Null<String>;

	/** The table that the foreign key points at, or null when this migration writes no foreign key. **/
	final toTable:Null<String>;
}

/** What the `operations` of the app say about foreign keys and indexes. Only the `up` direction counts. **/
private typedef ExplicitChanges = {
	/** `table.column` of each foreign key that an operation adds. **/
	final addedKeys:Map<String, Bool>;

	/** `table.column>target` of each foreign key that an operation removes and that must exist. The column is `*` when the operation names none. **/
	final removedKeys:Map<String, Bool>;

	/** `table.column` of each index on one column that an operation adds. **/
	final addedIndexes:Map<String, Bool>;
}

/**
	The foreign keys of a table that a migration creates from its model.

	Why: the key column has the name of `foreignKey` and the target table comes
	from the type of the association. `t.references :user, foreign_key: true`
	tells Rails neither. It then uses `user_id` and `users`, which are wrong for
	`@:belongsTo({foreignKey: "ownerId"}) user`, for `parent`, and for a model of
	a namespace. SQLite accepts a key to a table that does not exist, and the
	first insert fails.

	What: `lines` writes the column, its index, and the foreign key with the
	names that the model gives. It writes `foreign_key: true` when Rails derives
	the same table.

	A migration that has run stays in the app, and a new database runs it again
	with the Ruby of today. So the text is the old one when another migration of
	the app already repairs the key: it adds the key itself, or it removes the
	key to the wrong table.
**/
class RailsMigrationModelKeys {
	final metadata:RailsMigrationModelMetadata;
	var explicitChanges:Null<ExplicitChanges> = null;

	public function new(metadata:RailsMigrationModelMetadata) {
		this.metadata = metadata;
	}

	/** Forgets the operations of the previous compilation. **/
	public function reset():Void {
		explicitChanges = null;
	}

	/** The table that Rails derives for `t.references :name, foreign_key: true`. **/
	public static function derivedTable(name:String):String {
		return RailsInflections.pluralize(name);
	}

	/** The column that Rails derives for `add_foreign_key :from, :to`. **/
	public static function derivedColumn(toTable:String):String {
		return RailsInflections.singularize(toTable) + "_id";
	}

	/**
		The keys of a model in the order of its fields, one for each column.

		A polymorphic association has no single target table. A key with another
		`primaryKey` than `id` needs a unique index on that column before a
		database can use it in a foreign key. Both keep their plain columns, and
		`AddForeignKey` can add the constraint for the second.
	**/
	public function of(model:ClassType):Array<RailsModelKey> {
		var out:Array<RailsModelKey> = [];
		for (field in model.fields.get()) {
			if (!field.meta.has(":belongsTo") || !RailsAssociationColumns.referencesId(field)) {
				continue;
			}
			var association = RubyNaming.toMethodName(field.name);
			var column = RubyNaming.toMethodName(RailsAssociationColumns.foreignKeyOf(field));
			var target = RailsAssociationValidator.targetModel(field.type);
			var id = target == null ? null : RailsAssociationColumns.idColumn(target);
			var key:RailsModelKey = {
				association: association,
				column: column,
				referencedTable: (target == null ? null : metadata.tableName(target)) ?? derivedTable(association),
				textIdType: id != null
				&& RailsAssociationColumns.baseTypeName(id.type) == "String" ? metadata.columnInfo(id).railsType : null,
				wasReference: column == association + "_id" && !RailsAssociationColumns.namesPrimaryKey(field)
			};
			// Two associations can use one column. The one with the derived name decides.
			var same = Lambda.find(out, other -> other.column == column);
			if (same == null) {
				out.push(key);
			} else if (key.wasReference) {
				out[out.indexOf(same)] = key;
			}
		}
		return out;
	}

	/** The options of `create_table`: Rails makes a bigint `id` unless the model has a `String` one. **/
	public function tableOptions(model:ClassType):String {
		var id = RailsAssociationColumns.idColumn(model);
		if (id == null || !RailsAssociationColumns.isPrimaryKey(id) || RailsAssociationColumns.baseTypeName(id.type) != "String") {
			return "";
		}
		var info = metadata.columnInfo(id);
		RailsColumnChecks.check(model, id, info);
		return ", id: :" + info.railsType;
	}

	/**
		The Ruby of the column `info` of `table`, or null when the key needs no
		line of its own: the caller then writes a plain column and its index.

		`options` are the column options, such as `null: false`. `later` lists the
		tables that this migration creates after `table`. `indexedLater` is true
		when a later migration adds the index of the column.
	**/
	public function lines(table:String, key:RailsModelKey, info:RailsColumnInfo, options:Array<String>, later:Array<String>,
			indexedLater:Bool):Null<RailsModelKeyLines> {
		var name = StringTools.endsWith(key.column, "_id") ? key.column.substr(0, key.column.length - 3) : null;
		var derived = name == null ? null : derivedTable(name);
		if (key.wasReference && derived != key.referencedTable && removesKey(table, key.column, derived)) {
			return reference(key, name, options.concat(["foreign_key: true"]), derived);
		}
		// An operation that first removes the key replaces it, and needs it to exist.
		var addedElsewhere = changes().addedKeys.exists(table + "." + key.column) && !removesKey(table, key.column, key.referencedTable);
		if (addedElsewhere && !key.wasReference) {
			return null;
		}
		var writesKey = !addedElsewhere || derived == key.referencedTable;
		var deferred = writesKey && later.contains(key.referencedTable);
		var afterTables = !deferred ? null : "add_foreign_key :"
			+ table
			+ ", :"
			+ key.referencedTable
			+ (derivedColumn(key.referencedTable) == key.column ? "" : ", column: :" + key.column);
		var toTable = writesKey ? key.referencedTable : null;
		if (name == null) {
			return {name: key.column,
				column: "t."
				+ (info.dbType == null && key.textIdType == null ? "bigint" : keyType(key, info))
				+ " :"
				+ key.column
				+ [for (option in options) ", " + option].join(""),
				foreignKey: writesKey && !deferred ? "t.foreign_key :" + key.referencedTable + ", column: :" + key.column : null,
				afterTables: afterTables,
				toTable: toTable
			};
		}
		var all:Array<String> = [];
		// `t.references` makes a bigint column. Releases before this one ignored `dbType` of such an integer key.
		if (key.textIdType != null || (!key.wasReference && info.dbType != null && info.dbType != "bigint")) {
			all.push("type: :" + keyType(key, info));
		}
		all = all.concat(options);
		if (indexedLater) {
			all.push("index: false");
		} else if (info.index && info.unique) {
			all.push("index: { unique: true }");
		} else if (!key.wasReference && !info.index && changes().addedIndexes.exists(table + "." + key.column)) {
			all.push("index: false");
		}
		if (writesKey && !deferred) {
			all.push(derived == key.referencedTable ? "foreign_key: true" : "foreign_key: { to_table: :" + key.referencedTable + " }");
		}
		return reference(key, name, all, toTable, afterTables);
	}

	/** Whether an operation of the app removes the foreign key from `table.column` to `target`, and fails when there is none. **/
	public function removesKey(table:String, column:String, target:String):Bool {
		var removed = changes().removedKeys;
		return removed.exists(table + "." + column + ">" + target) || removed.exists(table + ".*>" + target);
	}

	static function reference(key:RailsModelKey, name:String, options:Array<String>, toTable:Null<String>, ?afterTables:String):RailsModelKeyLines {
		return {
			name: key.column,
			column: "t.references :" + name + [for (option in options) ", " + option].join(""),
			foreignKey: null,
			afterTables: afterTables,
			toTable: toTable
		};
	}

	static function keyType(key:RailsModelKey, info:RailsColumnInfo):String {
		return info.dbType ?? key.textIdType ?? info.railsType;
	}

	/** Reads the `operations` of every migration class once per compilation. **/
	function changes():ExplicitChanges {
		if (explicitChanges == null) {
			explicitChanges = {addedKeys: [], removedKeys: [], addedIndexes: []};
			for (moduleType in Context.getAllModuleTypes()) {
				switch (moduleType) {
					case TClassDecl(RubyTypeSnapshots.classOf(_) => migration) if (migration.meta.has(":railsMigration")):
						var operations = Lambda.find(migration.statics.get(), field -> field.name == "operations");
						readAll(operations == null ? null : operations.expr(), explicitChanges);
					case _:
				}
			}
		}
		return explicitChanges;
	}

	static function readAll(operations:Null<TypedExpr>, out:ExplicitChanges):Void {
		for (operation in arrayItems(operations)) {
			var args = arguments(operation);
			var name = args.length == 0 ? null : RailsMigrationDefaults.enumConstructor(operation);
			if (name == "Reversible") {
				readAll(args[0], out);
			} else if (name != null) {
				readOperation(name, identifier(args[0]), args, out);
			}
		}
	}

	static function readOperation(name:String, table:String, args:Array<TypedExpr>, out:ExplicitChanges):Void {
		switch (name) {
			case "AddForeignKey" if (args.length == 3):
				addKey(table, identifier(args[1]), args[2], out);
			case "RemoveForeignKey" | "RemoveForeignKeyExactly" if (args.length >= 2):
				removeKey(table, args[1], args.length > 2 ? objectField(args[2], "column") : null, out);
			case "AddIndex" if (args.length == 3):
				out.addedIndexes.set(table + "." + identifier(args[1]), true);
			case "ChangeTable" if (args.length == 2):
				for (item in arrayItems(objectField(args[1], "foreignKeys"))) {
					addKey(table, identifier(objectField(item, "toTable")), objectField(item, "options"), out);
				}
				for (item in arrayItems(objectField(args[1], "removeForeignKeys"))) {
					removeKey(table, objectField(item, "toTable"), objectField(item, "column"), out);
				}
				for (item in arrayItems(objectField(args[1], "columns"))) {
					var columns = RailsMigrationDefaults.enumConstructor(item) == "Index" ? arguments(item)[0] : null;
					switch (arrayItems(columns)) {
						case [column]: out.addedIndexes.set(table + "." + identifier(column), true);
						case _:
					}
				}
			case _:
		}
	}

	static function removeKey(table:String, toTable:Null<TypedExpr>, column:Null<TypedExpr>, out:ExplicitChanges):Void {
		out.removedKeys.set(table + "." + (column == null ? "*" : identifier(column)) + ">" + identifier(toTable), true);
	}

	static function addKey(table:String, toTable:String, options:Null<TypedExpr>, out:ExplicitChanges):Void {
		var column = options == null ? null : objectField(options, "column");
		out.addedKeys.set(table + "." + (column == null ? derivedColumn(toTable) : identifier(column)), true);
	}
}
#end

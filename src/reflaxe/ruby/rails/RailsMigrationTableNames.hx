package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.TypedExpr;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.naming.RubyNaming;

/** A table name that a migration operation reads, at the position of its literal. **/
typedef RailsMigrationTableReference = {
	/** The `MigrationOperation` constructor, for example `AddColumn`. **/
	final operation:String;

	final table:String;
	final pos:Position;
}

/** The table names in the operations of one migration. **/
typedef RailsMigrationTableNameFacts = {
	/** Names of tables that must already exist when the operation runs. **/
	final references:Array<RailsMigrationTableReference>;

	/** Names of tables that the operations create: `CreateTable`, the `RenameTable` target, and join tables. **/
	final created:Array<String>;
}

/** One migration as `RailsMigrationTableNames.check` sees it. **/
typedef RailsMigrationTableNameEntry = {
	/** The full Haxe type name of the migration class. **/
	final source:String;

	/** True when the migration lists `models` or `knownModels`: the operation checks already reject an unknown table. **/
	final checked:Bool;

	final externalTables:Array<String>;
	final facts:RailsMigrationTableNameFacts;
}

/**
	Finds a misspelled table name in a migration that has no table check.

	Why: a migration that lists neither `models` nor `knownModels` has no
	schema to check its names against, so `AddColumn("userz", ...)` compiled
	and failed only when Rails ran it. Such a migration may name a table that
	Rails owns and Haxe does not describe, so an unknown name alone is not an
	error.

	What: `facts` reads the typed `operations` literal of one migration and
	lists the table names it reads and creates. `check` builds the known
	tables of the compilation: the tables of the `@:railsModel` classes, the
	tables that a Haxe migration creates, and the `externalTables` entries.
	It reports a name in a migration without a table check when the name is
	not known but is one edit away from a known name: one letter added,
	removed, or replaced, or two adjacent letters swapped. A Rails-owned table
	with a different name is not reported.

	The report is a warning, because an existing application can hold such a
	name in a migration that has already run, and a Rails-owned table can be
	one edit away from a Haxe model table. `externalTables` names a Rails-owned
	table and ends the report for it. `-D reflaxe_ruby_strict_migration_tables`
	makes the report an error.

	A constructor parameter holds a table name when the parameter is named
	`table`, `fromTable`, `toTable`, `table1`, or `table2` in
	`rails.migration.MigrationOperation`. `CreateTable` creates its `table`,
	and `RenameTable` reads `from` and creates `to`. Names inside a column,
	reference, or option object are not read.
**/
class RailsMigrationTableNames {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_migration_tables";

	static final TABLE_PARAMETERS = ["table", "fromTable", "toTable", "table1", "table2"];

	/** Lists the table names of an `Array<MigrationOperation>` literal. A value that is not a literal adds nothing. **/
	public static function facts(operations:Null<TypedExpr>):RailsMigrationTableNameFacts {
		var out:RailsMigrationTableNameFacts = {references: [], created: []};
		for (operation in arrayItems(operations)) {
			operationFacts(operation, out);
		}
		return out;
	}

	static function operationFacts(expr:TypedExpr, out:RailsMigrationTableNameFacts):Void {
		switch (unwrap(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				if (field.name == "Reversible") {
					// Both lists run against the same schema: `up` on migrate, `down` on rollback.
					for (list in args) {
						for (operation in arrayItems(list)) {
							operationFacts(operation, out);
						}
					}
					return;
				}
				var parameters = switch (field.type) {
					case TFun(params, _): [for (param in params) param.name];
					case _: [];
				}
				for (index in 0...args.length) {
					var literal = typedStringLiteral(args[index]);
					var parameter = index < parameters.length ? parameters[index] : "";
					if (literal == null || literal == "") {
						continue;
					}
					var table = RubyNaming.toMethodName(literal);
					if ((field.name == "CreateTable" && parameter == "table") || (field.name == "RenameTable" && parameter == "to")) {
						out.created.push(table);
					} else if (TABLE_PARAMETERS.indexOf(parameter) != -1 || (field.name == "RenameTable" && parameter == "from")) {
						out.references.push({operation: field.name, table: table, pos: args[index].pos});
					}
				}
				if (field.name == "CreateJoinTable" && args.length == 3) {
					var joinTable = joinTableName(args);
					if (joinTable != null) {
						out.created.push(joinTable);
					}
				}
			case _:
		}
	}

	/**
		The table that `CreateJoinTable` creates: its `tableName` option, or the
		two table names in alphabetical order joined by `_`. Rails also removes
		a prefix that both names share; that case is not modelled.
	**/
	static function joinTableName(args:Array<TypedExpr>):Null<String> {
		switch (unwrap(args[2]).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					if (field.name == "tableName") {
						var name = typedStringLiteral(field.expr);
						return name == null || name == "" ? null : RubyNaming.toMethodName(name);
					}
				}
			case _:
		}
		var first = typedStringLiteral(args[0]);
		var second = typedStringLiteral(args[1]);
		if (first == null || second == null) {
			return null;
		}
		var names = [RubyNaming.toMethodName(first), RubyNaming.toMethodName(second)];
		names.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return names.join("_");
	}

	/**
		Reports each misspelled table name in the migrations that have no table
		check. `modelTables` maps the table of each `@:railsModel` class to the
		class name; it is called only when such a migration names a table.

		Call it once, when every migration of the compilation is known: a later
		migration can create the table that an earlier one names.
	**/
	public static function check(migrations:Array<RailsMigrationTableNameEntry>, modelTables:() -> Map<String, String>):Void {
		var unchecked = migrations.filter(migration -> !migration.checked && migration.facts.references.length > 0);
		if (unchecked.length == 0) {
			return;
		}
		var models = modelTables();
		var known:Map<String, String> = [];
		for (table => model in models) {
			known.set(table, "the table of " + model);
		}
		for (migration in migrations) {
			for (table in migration.facts.created) {
				if (!known.exists(table)) {
					known.set(table, "created by " + migration.source);
				}
			}
			for (table in migration.externalTables) {
				if (!known.exists(table)) {
					known.set(table, "listed in externalTables of " + migration.source);
				}
			}
		}
		var knownNames = [for (table in known.keys()) table];
		knownNames.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		for (migration in unchecked) {
			for (reference in migration.facts.references) {
				if (known.exists(reference.table)) {
					continue;
				}
				for (candidate in knownNames) {
					if (oneEditApart(reference.table, candidate)) {
						report(migration, reference, candidate, known.get(candidate), models.get(candidate));
						break;
					}
				}
			}
		}
	}

	/** True when one insertion, deletion, substitution, or swap of two adjacent letters turns `a` into `b`. **/
	static function oneEditApart(a:String, b:String):Bool {
		if (a == b || Math.abs(a.length - b.length) > 1) {
			return false;
		}
		var start = 0;
		while (start < a.length && start < b.length && a.charAt(start) == b.charAt(start)) {
			start++;
		}
		if (a.length == b.length) {
			if (a.substr(start + 1) == b.substr(start + 1)) {
				return true;
			}
			return a.charAt(start) == b.charAt(start + 1)
				&& a.charAt(start + 1) == b.charAt(start)
				&& a.substr(start + 2) == b.substr(start + 2);
		}
		return a.length > b.length ? a.substr(start + 1) == b.substr(start) : a.substr(start) == b.substr(start + 1);
	}

	static function report(migration:RailsMigrationTableNameEntry, reference:RailsMigrationTableReference, candidate:String, owner:String,
			model:Null<String>):Void {
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_TABLE_UNKNOWN)
			+ "@:railsMigration "
			+ reference.operation
			+ " names table \""
			+ reference.table
			+ "\", which no @:railsModel class, Haxe migration, or externalTables entry declares. Did you mean \""
			+ candidate
			+ "\" ("
			+ owner
			+ ")? "
			+ migration.source
			+ " lists no models or knownModels, so the compiler does not check its table names. Correct the name. If Rails owns \""
			+ reference.table
			+ "\", list it in externalTables."
			+ (model == null ? "" : " To check the table and column names of this migration against the model, add knownModels: [\"" + model + "\"].");
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, reference.pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", reference.pos);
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
}
#end

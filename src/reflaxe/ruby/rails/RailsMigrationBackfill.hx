package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.arguments;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.arrayItems;
import reflaxe.ruby.rails.RailsMigrationSchemaReplay.identifier;

/** One column that a backfill names, at the position of its literal. **/
typedef RailsBackfillColumn = {
	final name:String;
	final expr:TypedExpr;
}

/**
	Lowers `Backfill`, which gives a value to the rows that have none.

	Why: an `UPDATE` with a value for each row needs SQL that differs between
	databases (`||` is OR in MySQL), and one statement locks every row of a large
	table.

	What: Rails reads the rows in batches by primary key and writes each one with
	`update_columns`. Ruby joins the text, so the file has no SQL. The rows come
	through a class inside the migration. It has only the table name, so the
	model of the app can change or go away, and its callbacks, validations, and
	default scope do not run. `inheritance_column = nil` makes Rails read a `type`
	column as data.

	The rollback leaves the values: a row does not say whether the migration or
	the app wrote its value.
**/
class RailsMigrationBackfill {
	/** The classes that the `Backfill` operations of one migration use, as lines of the class body. **/
	public static function modelLines(operations:Null<TypedExpr>):Array<String> {
		var tables:Array<String> = [];
		collectTables(operations, tables);
		var lines:Array<String> = [];
		for (table in tables) {
			lines.push("  # Only the table, without the app model, which can change after this migration.");
			lines.push("  class " + className(table) + " < ActiveRecord::Base");
			lines.push("    self.table_name = " + RubyStringLiteral.quote(table));
			lines.push("    self.inheritance_column = nil");
			lines.push("  end");
			lines.push("");
		}
		return lines;
	}

	static function collectTables(operations:Null<TypedExpr>, tables:Array<String>):Void {
		for (operation in arrayItems(operations)) {
			var args = arguments(operation);
			switch (RailsMigrationDefaults.enumConstructor(operation)) {
				case "Reversible":
					for (list in args) {
						collectTables(list, tables);
					}
				case "Backfill" if (args.length == 4 && !tables.contains(identifier(args[0]))):
					tables.push(identifier(args[0]));
				case _:
			}
		}
	}

	/** The columns that the value reads. **/
	public static function sources(value:TypedExpr):Array<RailsBackfillColumn> {
		return [
			for (part in arrayItems(value))
				if (RailsMigrationDefaults.enumConstructor(part) == "ColumnPart") {name: identifier(arguments(part)[0]), expr: arguments(part)[0]}
		];
	}

	/** The Ruby statements that fill `column` of `table`. **/
	public static function lines(table:String, column:String, value:TypedExpr, options:TypedExpr):Array<String> {
		var model = className(table);
		return [
			model + ".reset_column_information",
			model + ".where(" + column + ": nil).find_each" + batchOption(options) + " do |row|",
			"  row.update_columns(" + column + ": " + valueCode(value, column) + ")",
			"end"
		];
	}

	static function className(table:String):String {
		return "Backfill" + RubyNaming.toConstantName(table);
	}

	static function valueCode(value:TypedExpr, target:String):String {
		var parts = arrayItems(value);
		if (parts.length == 0) {
			Context.error("@:railsMigration Backfill value must be an array literal with at least one TextPart or ColumnPart.", value.pos);
			return "nil";
		}
		for (source in sources(value)) {
			if (source.name == target) {
				Context.error("@:railsMigration Backfill of the column "
					+ target
					+ " cannot read that column: it is null in every row that the operation changes.",
					source.expr.pos);
			}
		}
		var single = parts.length == 1 ? sources(value) : [];
		if (single.length == 1) {
			return "row[:" + single[0].name + "]";
		}
		return "\"" + [for (part in parts) partCode(part)].join("") + "\"";
	}

	static function partCode(part:TypedExpr):String {
		var args = arguments(part);
		var text = args.length == 1 ? typedStringLiteral(args[0]) : null;
		return switch (RailsMigrationDefaults.enumConstructor(part)) {
			case "TextPart" if (text != null):
				var quoted = RubyStringLiteral.quote(text);
				quoted.substr(1, quoted.length - 2);
			case "ColumnPart" if (text != null):
				"#{row[:" + identifier(args[0]) + "]}";
			case _:
				Context.error("@:railsMigration Backfill value must contain TextPart(\"...\") and ColumnPart(\"...\") with String literals.", part.pos);
				"";
		}
	}

	/** `(batch_size: n)`, or nothing for the Rails default of 1000 rows. **/
	static function batchOption(options:TypedExpr):String {
		var out = "";
		switch (unwrap(options).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (unwrap(field.expr).expr) {
						case TConst(TInt(size)) if (field.name == "batchSize" && size > 0):
							out = "(batch_size: " + size + ")";
						case _:
							Context.error("@:railsMigration Backfill option " + field.name + " must be a positive Int literal.", field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration Backfill options must be an object literal, for example {}.", options.pos);
		}
		return out;
	}
}
#end

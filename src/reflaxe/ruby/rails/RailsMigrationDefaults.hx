package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/**
	The Ruby source of the typed migration defaults that are not a plain
	literal: JSON values and SQL expressions.

	Every `MigrationSqlDefault` value is one fixed SQL text of this class, so an
	author cannot write SQL here. The parentheses are part of the text: MySQL
	accepts an expression as a default only inside them, and SQLite and
	PostgreSQL remove them.
**/
class RailsMigrationDefaults {
	/** The Rails type of a `MigrationColumn` constructor, or null for an unknown name. **/
	public static function columnType(constructor:String):Null<String> {
		return switch (constructor) {
			case "StringColumn": "string";
			case "TextColumn": "text";
			case "IntegerColumn": "integer";
			case "BooleanColumn": "boolean";
			case "FloatColumn": "float";
			case "DecimalColumn": "decimal";
			case "DateColumn": "date";
			case "DateTimeColumn": "datetime";
			case "TimeColumn": "time";
			case "BinaryColumn": "binary";
			case "JsonColumn": "json";
			case "JsonbColumn": "jsonb";
			case _: null;
		}
	}

	/** Ruby source of a `MigrationSqlDefault`: Rails puts the text of a lambda into the SQL without quotes. **/
	public static function sqlCode(expr:TypedExpr, label:String):String {
		var sql = switch (enumConstructor(expr)) {
			case "CurrentTimestamp": "CURRENT_TIMESTAMP";
			case "CurrentDate": "CURRENT_DATE";
			case _: null;
		}
		if (sql == null) {
			Context.error("@:railsMigration " + label + " must be a MigrationSqlDefault value: CurrentTimestamp or CurrentDate.", expr.pos);
			return "nil";
		}
		return '-> { "($sql)" }';
	}

	/** Ruby source of `JsonDefault(text)`: the value that `text` spells, which Rails encodes again. **/
	public static function jsonCode(text:String, quote:String->String, pos:Position):String {
		var isNull = false;
		var isJson = try {
			isNull = haxe.Json.parse(text) == null;
			true;
		} catch (_:haxe.Exception) {
			false;
		}
		if (!isJson || isNull) {
			Context.error(tag()
				+ "@:railsMigration JsonDefault "
				+ (isNull ? "\"null\" gives no default. Write NullDefault." : quote(text)
					+ " is not JSON text. Write JSON, such as JsonDefault(\"{}\") for an empty object or JsonDefault(\"\\\"draft\\\"\") for a string."),
				pos);
		}
		return RailsMigrationSyntax.jsonDefault(text, quote(text));
	}

	/** Reports a column that has `defaultValue` and `defaultSql`. **/
	public static function requireOneDefault(fields:Array<{name:String, expr:TypedExpr}>, pos:Position):Void {
		if (Lambda.exists(fields, field -> field.name == "defaultValue")) {
			Context.error("@:railsMigration MigrationColumn takes defaultValue or defaultSql, not both: a column has one default. Remove one of them.", pos);
		}
	}

	/**
		Reports `JsonDefault` and `SqlDefault` as the value that `ChangeNull`
		writes to the rows without one. Rails quotes that value without the column
		type on SQLite and MySQL, and raises TypeError for an object or a lambda.
	**/
	public static function rejectRowValue(expr:TypedExpr, label:String):Void {
		var name = enumConstructor(expr);
		if (name == "JsonDefault" || name == "SqlDefault") {
			Context.error(tag()
				+ "@:railsMigration "
				+ label
				+ " cannot be "
				+ name
				+ ": Rails writes this value to the rows that have none, and raises TypeError for it on SQLite and MySQL. "
				+ "Fill the rows with DataMigration(up, down) first, then change the column without a default value.",
				expr.pos);
		}
	}

	/** The constructor name of an enum value, or null. **/
	public static function enumConstructor(expr:TypedExpr):Null<String> {
		return switch (unwrap(expr).expr) {
			case TField(_, FEnum(_, field)) | TCall({expr: TField(_, FEnum(_, field))}, _): field.name;
			case _: null;
		}
	}

	static function tag():String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MIGRATION_DEFAULT_MISMATCH);
	}
}
#end

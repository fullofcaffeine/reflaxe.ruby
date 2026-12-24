package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type.ClassType;
import reflaxe.macros.TypeNames;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.rails.RailsModelTables;

/**
	Finds declarations of a hand-written model that compile and do not do in
	Rails what they seem to do. The generators do not write them.

	Each one is a warning, because an app can have such a model that works. A
	define makes it an error.
**/
class ModelDeclarationChecks {
	public static inline final STRICT_TABLE_NAMES_DEFINE = "reflaxe_ruby_strict_model_table_names";
	public static inline final STRICT_DATE_COLUMNS_DEFINE = "reflaxe_ruby_strict_date_columns";

	public static function check(model:ClassType, fields:Array<Field>):Void {
		checkTableName(model);
		for (field in fields) {
			checkDateColumn(field);
		}
	}

	/** RHX2050: the default table name is not the one of Rails. **/
	static function checkTableName(model:ClassType):Void {
		if (model.isExtern || RailsModelTables.explicitName(model) != null) {
			return;
		}
		var name = RailsModelTables.majorOneName(model.name);
		var railsName = RailsModelTables.railsName(model.name);
		if (name == railsName) {
			return;
		}
		report(RailsDiagnosticCodes.MODEL_TABLE_NAME_DEFAULT,
			'@:railsModel of ${model.name} names no table, so RailsHx uses "$name". Rails uses "$railsName".' +
			' Write @:railsModel("$name") if the database has that table, or @:railsModel("$railsName") for a new one.',
			STRICT_TABLE_NAMES_DEFINE, model.meta.extract(":railsModel")[0].pos);
	}

	/** RHX2051: `Date` is the class of the Haxe standard library, and Rails returns another one. **/
	static function checkDateColumn(field:Field):Void {
		var column = field.meta == null ? null : Lambda.find(field.meta, entry -> entry.name == ":railsColumn");
		var type = switch (field.kind) {
			case FVar(TPath({name: "Null", params: [TPType(inner)]}), _): inner;
			case FVar(type, _): type;
			case _: null;
		}
		if (column == null || !isHaxeDate(type)) {
			return;
		}
		var time = switch (dbType(column)) {
			case "datetime" | "timestamp" | "timestamptz" | "time": true;
			case _: false;
		}
		var value = time ? "rails.active_support.TimeWithZone" : "ruby.Date";
		report(RailsDiagnosticCodes.MODEL_DATE_COLUMN,
			'@:railsColumn ${field.name} has the Haxe type Date, and Rails returns a $value.' +
			' A method such as getTime() then fails when the code runs, and Rails cannot save a Haxe Date.' + ' Declare the field as $value.',
			STRICT_DATE_COLUMNS_DEFINE, field.pos);
	}

	static function dbType(column:MetadataEntry):Null<String> {
		return switch (column.params) {
			case [{expr: EObjectDecl(options)}]:
				switch (Lambda.find(options, option -> option.field == "dbType")) {
					case {expr: {expr: EConst(CString(name, _))}}: name;
					case _: null;
				}
			case _: null;
		}
	}

	/** `Date` can also be an import of `ruby.Date`, so the name alone does not decide. **/
	static function isHaxeDate(type:Null<ComplexType>):Bool {
		return switch (type) {
			case TPath({pack: [], name: "Date", sub: null}):
				switch (TypeNames.findClass("Date")) {
					case {pack: [], name: "Date"}: true;
					case _: false;
				}
			case _: false;
		}
	}

	static function report(code:String, detail:String, define:String, pos:Position):Void {
		var message = RailsDiagnosticCodes.tag(code) + detail;
		if (Context.defined(define)) {
			UserCode.fail(message, pos);
		} else {
			TypingWarnings.warn(message + " Define " + define + " to make this an error.", pos);
		}
	}
}
#end

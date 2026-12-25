package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyCallableShape.RubyKeywordFieldContract;
import reflaxe.ruby.compiler.RubyCallableShape.RubyKeywordRecordContract;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/**
	The records inside one Ruby keyword: `cards_attributes: [{board_id: 1}]`.

	A Haxe structure is a Ruby Hash with the Haxe names of its fields as String
	keys. That is wrong for a record that a Ruby library reads by its own names,
	such as the nested attributes of a Rails model. `@:rubyKeywordRecords` on the
	keyword field says that its value is one such record or a list of them, and the
	field type is the schema: `@:native` and the naming rule give each Ruby name.

	A literal becomes a Hash with those names. For another value, such as a
	variable, Ruby renames the keys when the names differ.
**/
class RubyKeywordRecords {
	public static inline final META = ":rubyKeywordRecords";

	/** The block parameter of a rename. It hides no name that the block reads. **/
	static inline final RECORD = "record";

	/** The value of `field`, written in place: `[{title: "One"}]`. **/
	public static function literal(field:RubyKeywordFieldContract, value:TypedExpr, compile:TypedExpr->RubyExpr):RubyExpr {
		var records = field.records;
		var source = unwrapTypedExpr(value);
		return if (records == null) {
			compile(value);
		} else switch (source.expr) {
			case TArrayDecl(rows) if (records.list): RubyArray([for (row in rows) record(records, row, compile)]);
			case TObjectDecl(_): record(records, source, compile);
			case _: renamed(compile(value), records, records.list);
		}
	}

	/** The value of `field` in a stored carrier: `attrs["cardsAttributes"]`. **/
	public static function stored(carrier:RubyExpr, field:RubyKeywordFieldContract):RubyExpr {
		var value = RubyIndex(carrier, RubyString(field.haxeName));
		return field.records == null ? value : renamed(value, field.records, field.records.list);
	}

	static function record(records:RubyKeywordRecordContract, row:TypedExpr, compile:TypedExpr->RubyExpr):RubyExpr {
		return switch (unwrapTypedExpr(row).expr) {
			case TObjectDecl(values):
				RubySymbolHash([
					for (value in values) {
						var field = Lambda.find(records.fields, field -> field.haxeName == value.name);
						{key: field == null ? value.name : field.rubyName, value: compile(value.expr)};
					}
				]);
			case _: renamed(compile(row), records, false);
		}
	}

	static function renamed(value:RubyExpr, records:RubyKeywordRecordContract, list:Bool):RubyExpr {
		var names = [
			for (field in records.fields)
				if (field.haxeName != field.rubyName) {key: field.haxeName, value: RubyString(field.rubyName)}
		];
		if (names.length == 0) {
			return value;
		}
		var rename = (record:RubyExpr) -> RubyCall(record, "transform_keys", [RubyHash(names)]);
		return list ? RubyCallableCall(value, "map", [], {args: [RECORD], body: [RubyExprStatement(rename(RubyLocal(RECORD)))]}) : rename(value);
	}
}
#end

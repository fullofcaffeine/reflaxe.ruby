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
						field == null ? {key: value.name, value: compile(value.expr)} : {key: field.rubyName, value: literal(field, value.expr, compile)};
					}
				]);
			case _: renamed(compile(row), records, false);
		}
	}

	/**
		`depth` is 0 for the outer records and one more for the records inside them.
		These get their names first, and only when the record has them:
		`record.merge(record.slice("stepsAttributes").transform_values { ... })`.
	**/
	static function renamed(value:RubyExpr, records:RubyKeywordRecordContract, list:Bool, depth:Int = 0):RubyExpr {
		var suffix = depth == 0 ? "" : "_" + (depth + 1);
		var names = [
			for (field in records.fields)
				if (field.haxeName != field.rubyName) {key: field.haxeName, value: RubyString(field.rubyName)}
		];
		var inner = records.fields.filter(field -> field.records != null && needsNames(field.records));
		if (names.length == 0 && inner.length == 0) {
			return value;
		}
		var rename = (record:RubyExpr) -> {
			var renamedInside = [
				for (field in inner) {
					var rows = "value" + suffix;
					RubyCallableCall(RubyCall(record, "slice", [RubyString(field.haxeName)]), "transform_values", [], {
						args: [rows],
						body: [
							RubyExprStatement(renamed(RubyLocal(rows), field.records, field.records.list, depth + 1))
						]
					});
				}
			];
			var merged = inner.length == 0 ? record : RubyCall(record, "merge", renamedInside);
			return names.length == 0 ? merged : RubyCall(merged, "transform_keys", [RubyHash(names)]);
		};
		if (!list) {
			// The names of the inner records read the value again, so it needs a name.
			return inner.length == 0 ? rename(value) : RubyCallableCall(value, "then", [], {
				args: [RECORD + suffix],
				body: [RubyExprStatement(rename(RubyLocal(RECORD + suffix)))]
			});
		}
		return RubyCallableCall(value, "map", [], {args: [RECORD + suffix], body: [RubyExprStatement(rename(RubyLocal(RECORD + suffix)))]});
	}

	/** True when a key of the records, or of the records inside them, has another name in Ruby. **/
	static function needsNames(records:RubyKeywordRecordContract):Bool {
		return Lambda.exists(records.fields, field -> field.haxeName != field.rubyName
			|| (field.records != null && needsNames(field.records)));
	}
}
#end

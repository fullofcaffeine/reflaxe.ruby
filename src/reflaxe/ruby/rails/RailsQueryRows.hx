package reflaxe.ruby.rails;

import reflaxe.ruby.ast.RubyAST.RubyExpr;

/** One value of a typed row: its Haxe name, its place in the Ruby row, and how it becomes the Haxe type. **/
typedef RailsQueryRowValue = {
	final key:String;
	final place:Int;
	final reader:RailsQueryReader;
}

/**
	How a selected value becomes its Haxe type.

	A database can return another Ruby type than the column has: PostgreSQL gives
	the sum of a `bigint` column and every average as a decimal, SQLite gives the
	latest date of a group as text, and an enum column with integer values gives
	the integer. `rails.macros.QuerySpec` selects the reader by the Haxe type.
**/
enum RailsQueryReader {
	/** The value as Rails returns it. **/
	PlainValue;

	/** `to_i`, which also makes a sum of no rows 0. **/
	IntValue;

	/** `to_f`, which also makes a sum of no rows 0.0. **/
	FloatValue;

	NullableFloatValue;

	/** The attribute type of the model casts the value, as in a model read. **/
	AttributeValue(modelPath:String, column:String);
}

class RailsQueryRows {
	/** The Ruby hash of one Haxe row. `row` is the array of selected values. **/
	public static function hash(row:RubyExpr, values:Array<RailsQueryRowValue>):RubyExpr {
		return RubyHash([
			for (value in values)
				{key: value.key, value: read(RubyIndex(row, RubyInt(Std.string(value.place))), value.reader)}
		]);
	}

	/**
		The one row of `Projection.aggregate`.

		`pick` returns nil for `Model.none`, and one plain value for one selected
		value. An order has no effect on a total, and PostgreSQL refuses it.
	**/
	public static function aggregate(source:RubyExpr, nodes:Array<RubyExpr>, values:Array<RailsQueryRowValue>, rowName:String):RubyExpr {
		var picked = RubyCall(RubyCall(source, "unscope", [RubySymbol("order")]), "pick", nodes);
		var row = nodes.length == 1 ? RubyArray([picked]) : RubyBinary("||", picked, RubyArray([]));
		return RubyCallableCall(row, "then", [], {
			args: [rowName],
			body: [RubyExprStatement(hash(RubyLocal(rowName), values))]
		});
	}

	static function read(value:RubyExpr, reader:RailsQueryReader):RubyExpr {
		return switch (reader) {
			case PlainValue: value;
			case IntValue: RubyCall(value, "to_i", []);
			case FloatValue: RubyCall(value, "to_f", []);
			case NullableFloatValue: RubyBinary("&&", value, RubyCall(value, "to_f", []));
			case AttributeValue(modelPath, column):
				RubyCall(RubyCall(RubyConstantPath(modelPath), "type_for_attribute", [RubySymbol(column)]), "deserialize", [value]);
		}
	}
}

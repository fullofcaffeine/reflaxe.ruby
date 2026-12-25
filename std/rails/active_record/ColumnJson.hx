package rails.active_record;

/**
	The JSON value of a column whose Ruby object is not its Haxe type.

	Only for the expansion of `asJson`. Each template is fixed here, and its value
	is a column or a method of a record. A date gets the text that Rails gives it
	in JSON. A decimal column holds a `BigDecimal`, which Rails sends as a text, so
	a client that expects a number would get `"10.1"`.
**/
@:rubyNoEmit
@:rubyAllowRaw
@:noCompletion
extern class ColumnJson {
	@:rubyExtensionExpr({schema: 1, template: "{0}.iso8601"})
	static function date(value:ruby.Date):String;

	@:rubyExtensionExpr({schema: 1, template: "{0}&.iso8601"})
	static function nullableDate(value:Null<ruby.Date>):Null<String>;

	// The three digits are the default of Rails, `ActiveSupport::JSON::Encoding.time_precision`.
	// A `datetime` column with the Haxe type `ruby.Time` also holds a `TimeWithZone`.
	@:overload(function(value:ruby.Time):String {})
	@:rubyExtensionExpr({schema: 1, template: "{0}.iso8601(3)"})
	static function time(value:rails.active_support.TimeWithZone):String;

	@:overload(function(value:Null<ruby.Time>):Null<String> {})
	@:rubyExtensionExpr({schema: 1, template: "{0}&.iso8601(3)"})
	static function nullableTime(value:Null<rails.active_support.TimeWithZone>):Null<String>;

	@:rubyExtensionExpr({schema: 1, template: "{0}.to_f"})
	static function number(value:Float):Float;

	@:rubyExtensionExpr({schema: 1, template: "{0}&.to_f"})
	static function nullableNumber(value:Null<Float>):Null<Float>;
}

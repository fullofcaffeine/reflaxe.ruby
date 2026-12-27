package rails.active_support;

/**
	The Rails durations of a whole number: `2.days()`, `90.minutes()`.

	Use with `using rails.active_support.Durations;`. Each method is a direct call
	of the ActiveSupport method on the Ruby Integer.
**/
@:rubyRequire("active_support")
@:rubyRequire("active_support/time")
@:rubyPatch(Int)
extern class Durations {
	public static function seconds(count:Int):Duration;
	public static function minutes(count:Int):Duration;
	public static function hours(count:Int):Duration;
	public static function days(count:Int):Duration;
	public static function weeks(count:Int):Duration;
	public static function months(count:Int):Duration;
	public static function years(count:Int):Duration;
}

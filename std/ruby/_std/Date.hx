package;

/**
	Ruby-backed Haxe `Date`.

	Haxe `Date` constructors/components are local-time oriented, while UTC
	accessors read the same instant through Ruby `Time#getutc`. `fromString()`
	uses a compact generated Ruby parser because Ruby's broader date parsing
	accepts input that Haxe does not promise. The compiler emits this owned type
	as `HxDate` in `hx_date.rb` so it can coexist with Ruby's `Date` library.
**/
class Date {
	public function new(year:Int, month:Int, day:Int, hours:Int, minutes:Int, seconds:Int) {
		untyped __ruby__("@native_time = {0}", localTime(year, month, day, hours, minutes, seconds));
	}

	/**
		The local time of the fields. A field out of its range moves the next one,
		as on every Haxe target: day 32 of January is the first of February, and
		month -1 is December of the year before. Ruby's `Time.local` raises for
		such a field. The sum then runs on UTC, which has no clock change, and its
		fields give the local time.
	**/
	static function localTime(year:Int, month:Int, day:Int, hours:Int, minutes:Int, seconds:Int):Dynamic {
		return
			untyped __ruby__("begin; Time.local({0}, {1} + 1, {2}, {3}, {4}, {5}); rescue ArgumentError; utc = Time.utc({0} + {1}.div(12), {1} % 12 + 1) + ((({2} - 1) * 24 + {3}) * 60 + {4}) * 60 + {5}; Time.local(utc.year, utc.month, utc.day, utc.hour, utc.min, utc.sec); end",
			year, month, day, hours, minutes, seconds);
	}

	public static function now():Date {
		return fromRubyTime(untyped __ruby__("Time.now"));
	}

	public static function fromTime(time:Float):Date {
		return fromRubyTime(untyped __ruby__("Time.at({0} / 1000.0).getlocal", time));
	}

	public static function fromString(value:String):Date {
		return
			fromRubyTime(untyped __ruby__("(begin string = {0}.to_s; if (match = /\\A(\\d{4})-(\\d{2})-(\\d{2})[ T](\\d{2}):(\\d{2}):(\\d{2})\\z/.match(string)); local_time(match[1].to_i, match[2].to_i - 1, match[3].to_i, match[4].to_i, match[5].to_i, match[6].to_i); elsif (match = /\\A(\\d{4})-(\\d{2})-(\\d{2})\\z/.match(string)); local_time(match[1].to_i, match[2].to_i - 1, match[3].to_i, 0, 0, 0); elsif (match = /\\A(\\d{2}):(\\d{2}):(\\d{2})\\z/.match(string)); Time.at((match[1].to_i * 3600) + (match[2].to_i * 60) + match[3].to_i).getlocal; else raise ArgumentError, 'Invalid date format'; end end)",
			value));
	}

	public function getTime():Float {
		return untyped __ruby__("@native_time.to_f * 1000.0");
	}

	public function getFullYear():Int {
		return untyped __ruby__("@native_time.year");
	}

	public function getMonth():Int {
		return untyped __ruby__("@native_time.month - 1");
	}

	public function getDate():Int {
		return untyped __ruby__("@native_time.day");
	}

	public function getDay():Int {
		return untyped __ruby__("@native_time.wday");
	}

	public function getHours():Int {
		return untyped __ruby__("@native_time.hour");
	}

	public function getMinutes():Int {
		return untyped __ruby__("@native_time.min");
	}

	public function getSeconds():Int {
		return untyped __ruby__("@native_time.sec");
	}

	public function getUTCFullYear():Int {
		return untyped __ruby__("@native_time.getutc.year");
	}

	public function getUTCMonth():Int {
		return untyped __ruby__("@native_time.getutc.month - 1");
	}

	public function getUTCDate():Int {
		return untyped __ruby__("@native_time.getutc.day");
	}

	public function getUTCDay():Int {
		return untyped __ruby__("@native_time.getutc.wday");
	}

	public function getUTCHours():Int {
		return untyped __ruby__("@native_time.getutc.hour");
	}

	public function getUTCMinutes():Int {
		return untyped __ruby__("@native_time.getutc.min");
	}

	public function getUTCSeconds():Int {
		return untyped __ruby__("@native_time.getutc.sec");
	}

	public function getTimezoneOffset():Int {
		return untyped __ruby__("(-@native_time.utc_offset / 60).to_i");
	}

	public function toString():String {
		return untyped __ruby__("@native_time.strftime('%Y-%m-%d %H:%M:%S')");
	}

	/** Ruby text of the date, for a view or a Ruby string that prints it: Ruby calls `to_s`, not the Haxe `toString`. **/
	@:noCompletion @:keep @:native("to_s") public function rubyText():String {
		return toString();
	}

	static function fromRubyTime(value:Dynamic):Date {
		var date = new Date(1970, 0, 1, 0, 0, 0);
		untyped __ruby__("{0}.instance_variable_set(:@native_time, {1})", date, value);
		return date;
	}
}

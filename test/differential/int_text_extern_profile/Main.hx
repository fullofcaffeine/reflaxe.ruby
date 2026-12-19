// The text of the result of an extern method declared to return Int (bead haxe_ruby-xq5l.19).
// ruby_first trusts the declaration and prints the result with Ruby `to_s`; portable keeps
// HXRuby.stringify. The two agree while the Ruby method keeps the contract (`sqrt`). A Ruby
// method that returns nil where the extern says Int (`try_convert`) prints `null` on the
// interpreter and in portable, and empty text in ruby_first: an intentional difference, see
// docs/profiles.md "Text Of Values". The interpreter cannot call Ruby, so it runs a Haxe class
// with the same results.
#if interp
class RubyInteger {
	public static function sqrt(value:Int):Int
		return Std.int(Math.sqrt(value));

	public static function tryConvert(value:String):Int
		return null;
}
#else
@:native("Integer")
extern class RubyInteger {
	static function sqrt(value:Int):Int;
	@:native("try_convert") static function tryConvert(value:String):Int;
}
#end

class Main {
	static function main() {
		Sys.println("sqrt=" + RubyInteger.sqrt(16) + " " + Std.string(RubyInteger.sqrt(10)));
		Sys.println("missing=" + RubyInteger.tryConvert("seven"));
	}
}

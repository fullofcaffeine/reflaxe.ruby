// An inline function with a default or an optional argument that becomes a native Ruby block
// (haxe_ruby-jlqg.36). The default applies to a missing and to a null argument; a second method keeps
// the block as a value.
class Blocks {
	@:rubyBlockArg
	public static function each(visit:Null<Int>->Void):Void {
		visit(1);
		visit(null);
	}

	@:rubyBlockArg
	public static function optional(format:?Null<Int>->String):String {
		return format() + "," + format(null) + "," + format(7);
	}

	@:rubyBlockArg
	public static function second(format:Int->?String->String):String {
		return format(1) + "," + format(2, null) + "," + format(3, "z");
	}

	@:rubyBlockArg
	public static function kept(format:?Null<Int>->String):() -> String {
		var held = format;
		return () -> held() + held(null) + held(8);
	}
}

class Main {
	static function main():Void {
		var seen = [];
		Blocks.each(function(n:Null<Int> = 5) seen.push(n));
		Sys.println("each: " + seen);
		Sys.println("default: " + Blocks.optional(function(n:Null<Int> = 5) return "v" + n));
		Sys.println("negative: " + Blocks.optional(function(n:Null<Int> = -1) return "v" + n));
		Sys.println("no default: " + Blocks.optional(function(?n:Null<Int>) return "v" + n));
		Sys.println("second: " + Blocks.second(function(n:Int, text:String = "a|b") return n + text));
		Sys.println("kept: " + Blocks.kept(function(n:Null<Int> = 5) return "k" + n)());
		Sys.println("nested: " + Blocks.optional(function(n:Null<Int> = 5) {
			return Blocks.second(function(m:Int, text:String = "d") return n + text + m);
		}));
		var values:Array<Null<Int>> = [1, null, 3];
		Sys.println("map: " + values.map(function(n:Null<Int> = 9) return n));
		Sys.println("early return: " + Blocks.optional(function(n:Null<Int> = 5) {
			if (n == 5) {
				return "five";
			}
			return "v" + n;
		}));
	}
}

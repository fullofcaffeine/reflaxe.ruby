// The opt-in Array.toString lowering must read the receiver once and keep
// Haxe's text for null elements. A user method with the same name can return
// null even with a String result, so printing its result still needs conversion.
class NullText {
	public function new() {}

	public function toString():String
		return null;
}

class Main {
	static var calls = 0;

	static function counted():Array<Int> {
		calls++;
		return [1, 2];
	}

	static function main() {
		Sys.println(counted().toString());
		Sys.println(calls);
		var words:Array<String> = ["one", null];
		Sys.print(words.toString());
		Sys.println(Std.string(words.toString()));
		Sys.println(new NullText().toString());
	}
}

// A browser that cuts a text inside an emoji sends half of a surrogate pair.
// Haxe's parser also loses a `\u` escape that follows such a half. RubyHx keeps
// it, so that case is only in test/runtime/hxruby_test.rb.
class Main {
	static function show(json:String):Void {
		var text:String = haxe.Json.parse(json);
		Sys.println(json + " " + [for (i in 0...text.length) StringTools.hex(StringTools.fastCodeAt(text, i), 4)].join(" "));
	}

	static function main():Void {
		show('"\\ud800"');
		show('"\\uD83Dx"');
		show('"\\ud83d\\ude00"');
		show('"\\ud83d\\n"');
		show('"\\\\ud800"');
		show('"\\\\\\ud800"');
		show('"é\\ud800é"');
		var fields:haxe.DynamicAccess<Int> = haxe.Json.parse('{"a\\ud800":1}');
		for (name in fields.keys()) {
			Sys.println(name == "a\u{FFFD}");
		}
	}
}

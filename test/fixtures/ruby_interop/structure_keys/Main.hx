// Runtime fixture for `scripts/ci/ruby-interop-smoke.js`.
//
// Locks what Ruby code gets when it passes its own Hash to a generated method
// that takes a Haxe structure. By default the field helpers also find Symbol
// keys, so `StructureKeys.describe({title: "symbol", priority: 2})` from Ruby
// reads both fields, and a field of `nil` reads as null. With
// `-D reflaxe_ruby_string_key_structures` the user promises String keys: the
// same Hash reads as if its fields were absent, and a field of `nil` raises,
// as Haxe does. The smoke compiles this file both ways, checks that `Draft` is
// a structure the define indexes, and compares each run with its own expected
// stdout. The Ruby caller is `support/structure_caller.rb`.

/** Only object literals make this structure, so the define indexes its fields. **/
typedef Draft = {
	var title:String;
	var priority:Int;
}

/** Ruby code that calls the generated methods below with Symbol-key Hashes. **/
@:rubyRequireRelative("./support/structure_caller")
@:native("StructureCaller")
extern class StructureCaller {
	public static function run():Void;
}

/** Generated methods that a Ruby caller uses as ordinary Ruby. **/
class StructureKeys {
	public static function describe(draft:Draft):String {
		return draft.title + "/" + draft.priority;
	}

	public static function bump(draft:Draft):Int {
		draft.priority += 1;
		return draft.priority;
	}
}

class Main {
	static function main() {
		// A Haxe caller passes an object literal, a String-key Hash, in both modes.
		Sys.println(StructureKeys.describe({title: "literal", priority: 1}));
		StructureCaller.run();
	}
}

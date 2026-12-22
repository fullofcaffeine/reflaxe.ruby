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
//
// A write stores the String key and also changes a Symbol key that exists, so
// the Ruby owner of a Symbol-key Hash sees the value that Haxe wrote
// (haxe_ruby-jlqg.98). A reflective write stores the String key only. With the
// define a typed write is a String-key index as before.

/** Only object literals make this structure, so the define indexes its fields. **/
typedef Draft = {
	var title:String;
	var priority:Int;
}

typedef Ticket = {
	var draft:Draft;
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

	/** Each write is another operation on the same field. **/
	public static function rewrite(draft:Draft):String {
		draft.title = "written";
		draft.title += "!";
		var before = draft.priority++;
		return draft.title + "/" + before + "/" + draft.priority;
	}

	public static function rewriteNested(ticket:Ticket):String {
		ticket.draft.title += " inside";
		return ticket.draft.title;
	}

	public static function rewriteUntyped(value:Dynamic):String {
		value.title += " untyped";
		value.priority += 1;
		value.owner ??= "nobody";
		return Reflect.fields(value).join(",");
	}

	/** The name can come from input, as the caller shows. **/
	public static function assign(value:Dynamic, field:String, input:Dynamic):Bool {
		if (field == "locked") {
			return false;
		}
		Reflect.setField(value, field, input);
		Reflect.setProperty(value, field, Std.string(Reflect.field(value, field)) + "+");
		return true;
	}

	public static function remove(value:Dynamic, field:String):String {
		var removed = Reflect.deleteField(value, field);
		return removed + " " + Reflect.hasField(value, field);
	}

	public static function text(value:Dynamic):String {
		var copy = Reflect.copy(value);
		copy.title = "copy";
		return Std.string(value) + " " + haxe.Json.stringify(value) + " " + copy.title;
	}
}

class Main {
	static function main() {
		// A Haxe caller passes an object literal, a String-key Hash, in both modes.
		Sys.println(StructureKeys.describe({title: "literal", priority: 1}));
		StructureCaller.run();
	}
}

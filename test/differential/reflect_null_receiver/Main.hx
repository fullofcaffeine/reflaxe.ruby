// Reflect on a null object. Reads and Reflect.deleteField give an empty answer, and a write in Haxe
// source (`d.x = 1`) raises. For Reflect.setField and setProperty on null Haxe says "the result is
// unspecified": the interpreter raises, and Ruby ignores the write in both profiles (docs/profiles.md,
// haxe_ruby-jlqg.33). `ignored` therefore states that answer on the interpreter and measures it in Ruby.
class Main {
	static var calls = 0;

	static function absent():Dynamic {
		return null;
	}

	static function next():Int {
		return ++calls;
	}

	static function raises(name:String, run:() -> Void):Void {
		var raised = try {
			run();
			false;
		} catch (_:haxe.Exception) {
			true;
		}
		Sys.println(name + " raises: " + raised);
	}

	static function ignored(name:String, run:() -> Void):Void {
		#if eval
		next();
		Sys.println(name + " raises: false");
		#else
		raises(name, run);
		#end
	}

	static function main():Void {
		var object = absent();
		Sys.println("hasField: " + Reflect.hasField(object, "x"));
		Sys.println("field: " + Std.string(Reflect.field(object, "x")));
		Sys.println("getProperty: " + Std.string(Reflect.getProperty(object, "x")));
		Sys.println("fields: " + Reflect.fields(object).length);
		Sys.println("deleteField: " + Reflect.deleteField(object, "x"));
		raises("write", () -> object.x = 1);
		ignored("setField", () -> Reflect.setField(object, "x", next()));
		ignored("setProperty", () -> Reflect.setProperty(object, "x", next()));
		Sys.println("arguments evaluated: " + calls);
		Sys.println("still null: " + (object == null));
	}
}

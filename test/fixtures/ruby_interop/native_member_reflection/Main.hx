/**
	Reflection of `@:native` members of an object. Haxe targets store such a member
	under its native name only, so this is no differential fixture: this target
	lists the Haxe name, and finds the member by both names.
**/
class Base {
	public var end = 1;
	@:native("ruby_name") public var renamed = 2;
	@:native("rubyText") public var text = "t";
	@:native("user_id") public var userId = 3;
	@:native("Upper") public var up:String;

	@:native("rubyReady") public function isReady():Bool
		return true;

	// Only the direct call reaches a method that Ruby cannot store as a variable name.
	@:native("save!") public function store():String
		return "stored";

	// A function value is not listed: haxe.Serializer would refuse the object.
	@:native("handler") public dynamic function onEvent():String
		return "default";

	public function new() {}
}

class Child extends Base {
	public var own = 4;

	override public function isReady():Bool
		return false;
}

// A native name that is also the Haxe name of another member: the native name wins, as in Haxe.
class Swapped {
	@:native("second") public var first = "one";
	@:native("third") public var second = "two";

	public function new() {}
}

class Statics {
	@:native("ruby_total") public static var total = 5;

	@:native("ruby_save") public static function save():String
		return "saved";

	@:native("RUBY_LIMIT") public static inline var LIMIT = 6;
}

class Main {
	static function sorted(names:Array<String>):String {
		names.sort(Reflect.compare);
		return names.join("|");
	}

	static function read(object:Dynamic, names:Array<String>) {
		for (name in names) {
			var value:Dynamic = Reflect.field(object, name);
			Sys.println(name + " " + Reflect.hasField(object, name) + " " + (Reflect.isFunction(value) ? "function" : Std.string(value)));
		}
	}

	static function main() {
		var child = new Child();
		Sys.println(sorted(Reflect.fields(child)));
		read(child, [
			"end",
			"renamed",
			"ruby_name",
			"text",
			"rubyText",
			"userId",
			"user_id",
			"up",
			"Upper",
			"isReady",
			"rubyReady",
			"store",
			"save!",
			"onEvent",
			"own",
			"missing"
		]);
		Sys.println(Reflect.callMethod(child, Reflect.field(child, "isReady"), []));

		Reflect.setField(child, "renamed", 20);
		Reflect.setProperty(child, "text", "new");
		Sys.println(child.renamed + " " + child.text);
		var structure:{renamed:Int} = child;
		structure.renamed += 1;
		Sys.println(child.renamed);

		var json:Dynamic = haxe.Json.parse(haxe.Json.stringify(new Base()));
		Sys.println(sorted(Reflect.fields(json)) + " " + json.renamed + " " + json.text);
		var copy:Dynamic = Reflect.copy(new Base());
		Sys.println(copy.renamed + " " + copy.text + " " + copy.userId);
		var restored:Child = haxe.Unserializer.run(haxe.Serializer.run(child));
		Sys.println(restored.renamed + " " + restored.text + " " + restored.own);

		var swapped = new Swapped();
		Sys.println(Reflect.field(swapped, "first") + " " + Reflect.field(swapped, "second") + " " + Reflect.field(swapped, "third"));
		Sys.println(sorted(Type.getClassFields(Statics)));
		read(Statics, ["total", "ruby_total", "save", "ruby_save", "LIMIT", "RUBY_LIMIT"]);
	}
}

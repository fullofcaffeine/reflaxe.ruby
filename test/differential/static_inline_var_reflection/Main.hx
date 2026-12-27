// Checks that reflection of a class value sees a `static inline var` (haxe_ruby-jlqg.115). The
// compiler writes its value at each use and the class has no Ruby member for it, but Haxe lists it
// in Type.getClassFields and Reflect.fields, and Reflect.hasField, field, and getProperty find it.
// The names are compared, not only the count. The cases: each kind of constant (an enum value and a
// class too), a private one, a class with nothing else, a name that Ruby's Class or the reserved
// list also has (`name`, `hash`, `send`), a static inline function, a subclass, which does not list
// the statics of its parent, and an untyped read of the class.
enum Color {
	Red;
	Mix(share:Int);
}

class Constants {
	public static inline var count = 3;
	static inline var secret = "p";
	public static inline final LIMIT:Int = 9;
	public static inline var joined = "a\n#{1}" + 1;
	public static inline var ratio:Float = 3;
	public static inline var huge = 1e30;
	public static inline var negative = -1.5;
	public static inline var off = false;
	public static inline var nothing:String = null;
	public static inline var derived = count + 1;
	public static inline var camelCase = "cc";
	public static inline var color = Color.Red;
	public static inline var type = Color;
	public static inline var owner = Main;
	public static inline var name = "nm";
	public static inline var hash = 4;
	public static inline var send = 5;
	public static var stored = 1;
	public static var unset:String;

	public static inline function doubled(value:Int):Int
		return value * 2;

	public static function plain():Int
		return 1;

	public var item = 1;

	public inline function read():Int
		return item;

	public function new() {}
}

class OnlyInline {
	public static inline var A = 1;
	public static inline var B = "b";
}

class Child extends Constants {
	public static inline var own = 1;
}

class Main {
	static function sorted(names:Array<String>):String {
		names.sort(Reflect.compare);
		return names.join("|");
	}

	static function show(type:Class<Dynamic>) {
		Sys.println(Type.getClassName(type));
		Sys.println("class fields " + sorted(Type.getClassFields(type)));
		Sys.println("instance fields " + sorted(Type.getInstanceFields(type)));
		var names = Reflect.fields(type);
		Sys.println("fields " + sorted(names));
		for (name in names) {
			var value:Dynamic = Reflect.field(type, name);
			var text = Reflect.isFunction(value) ? "function" : Std.string(value);
			var property:Dynamic = Reflect.getProperty(type, name);
			var same = Reflect.isFunction(value) || Std.string(property) == text;
			Sys.println(name + " " + Reflect.hasField(type, name) + " " + text + " " + same);
		}
		Sys.println(Reflect.hasField(type, "missing") + " " + Reflect.field(type, "missing"));
	}

	static function main() {
		show(Constants);
		show(OnlyInline);
		show(Child);
		Sys.println(Reflect.field(Constants, "color") == Color.Red);
		Sys.println(Reflect.field(Constants, "owner") == Main);
		Sys.println(Reflect.callMethod(Constants, Reflect.field(Constants, "doubled"), [4]));
		var untypedClass:Dynamic = Constants;
		Sys.println(untypedClass.name);
		Sys.println(untypedClass.hash + 1);
		Sys.println(Type.getEnumName(untypedClass.type));
		// A write by name does not change the constant in typed code.
		Reflect.setField(Constants, "count", 30);
		Sys.println(Reflect.field(Constants, "count") + " " + Constants.count);
	}
}

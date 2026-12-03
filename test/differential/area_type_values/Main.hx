// Area fixture: classes and enums used as values: a switch on a Class or Enum value, Std.isOfType against Class and Enum, and a reflective read of a static constant such as Math.PI. Each case here
// matches the interpreter under both profiles, so the fixture protects them all against a regression. From beads haxe_ruby-jlqg.50, .51, and .54.
class Animal {
	public static var count:Int = 3;
	public static var label(default, null):String = "animal";
	public static var computed(get, never):Int;

	static function get_computed():Int
		return count * 2;

	public function new() {}
}

class Dog extends Animal {}

class Config {
	public static var limit:Int = 10;
	public static var maxSize(default, null):Int = 20;
	static var hiddenCount:Int = 1;

	public static function reset():Void {}
}

interface Walker {}

enum Color {
	Red;
	Rgb(r:Int);
}

enum Shape {
	Dot;
}

class Main {
	static var calls = 0;

	static function describe(c:Class<Dynamic>):String {
		return switch (c) {
			case String: "string";
			case Array: "array";
			case Animal: "animal";
			case Dog: "dog";
			default: "other";
		}
	}

	static function describeEnum(e:Enum<Dynamic>):String {
		return switch (e) {
			case Color: "color";
			case Shape: "shape";
			default: "other";
		}
	}

	static function describeDynamic(v:Dynamic):String {
		return switch (v) {
			case String: "string class";
			case Color: "color enum";
			case 1: "one";
			case "x": "text x";
			default: "other";
		}
	}

	static function sorted(names:Array<String>):Array<String> {
		names.sort(Reflect.compare);
		return names;
	}

	static function next(c:Class<Dynamic>):Class<Dynamic> {
		calls++;
		return c;
	}

	static function main() {
		// haxe_ruby-jlqg.50: switch on a Class value compares the class itself.
		trace(describe(String));
		trace(describe(Array));
		trace(describe(Animal));
		trace(describe(Dog));
		trace(describe(Main));
		trace(describe(Type.getClass("text")));
		trace(describe(Type.getClass(new Dog())));
		trace(describe(Type.getClass([1])));
		trace(describe(null));
		trace(describeEnum(Color));
		trace(describeEnum(Shape));
		trace(describeEnum(Type.getEnum(Rgb(1))));
		trace(describeEnum(null));
		trace(describeDynamic(String));
		trace(describeDynamic(Color));
		trace(describeDynamic(1));
		trace(describeDynamic("x"));
		trace(describeDynamic("y"));
		trace(describeDynamic(Dog));

		// The subject is evaluated once.
		var seen = switch (next(Dog)) {
			case Animal: "animal";
			case Dog: "dog";
			default: "other";
		}
		trace(seen + " " + calls);

		// Several classes in one case, a guard, and a statement switch.
		var grouped = [];
		for (c in ([String, Array, Animal, Dog, Main] : Array<Class<Dynamic>>)) {
			switch (c) {
				case String | Array:
					grouped.push("core");
				case Animal if (calls > 100):
					grouped.push("never");
				case Animal | Dog:
					grouped.push("pet");
				default:
					grouped.push("other");
			}
		}
		trace(grouped.join(","));

		// An instance still matches by value, not by class.
		var text:Dynamic = "String";
		trace(switch (text) {
			case "String": "text";
			default: "other";
		});

		// haxe_ruby-jlqg.51: Std.isOfType against Class and Enum.
		var cls:Dynamic = Animal;
		var en:Dynamic = Color;
		var one:Dynamic = 1;
		var str:Dynamic = "s";
		var inst:Dynamic = new Animal();
		var ev:Dynamic = Red;
		var nothing:Dynamic = null;
		trace(Std.isOfType(Animal, Class));
		trace(Std.isOfType(cls, Class));
		trace(Std.isOfType(String, Class));
		trace(Std.isOfType(Array, Class));
		trace(Std.isOfType(Color, Enum));
		trace(Std.isOfType(en, Enum));
		trace(Std.isOfType(cls, Enum));
		trace(Std.isOfType(en, Class));
		trace(Std.isOfType(one, Class));
		trace(Std.isOfType(one, Enum));
		trace(Std.isOfType(str, Class));
		trace(Std.isOfType(inst, Class));
		trace(Std.isOfType(ev, Enum));
		trace(Std.isOfType(ev, Class));
		trace(Std.isOfType(nothing, Class));
		trace(Std.isOfType(nothing, Enum));
		trace(Std.isOfType(cls, Dynamic));
		trace(Std.isOfType(en, Dynamic));
		var classType:Dynamic = Class;
		var enumType:Dynamic = Enum;
		trace(Std.isOfType(cls, classType));
		trace(Std.isOfType(en, enumType));
		trace(Std.isOfType(one, classType));
		trace(Std.isOfType(cls, enumType));
		// Every type value but an enum is a Class, and only an enum is an Enum.
		var typeValues:Array<Dynamic> = [
			Walker, Math, Main, Shape, Int, Float, Bool, Dynamic, Class, Enum, Std, [1], {a: 1}, Main.main
		];
		trace([
			for (value in typeValues)
				Std.isOfType(value, Class) ? "c" : Std.isOfType(value, Enum) ? "e" : "-"
		].join(""));

		// haxe_ruby-jlqg.54: a reflective read of a static constant gives the value.
		var m:Dynamic = Math;
		trace(Reflect.field(m, "PI") > 3);
		trace(Reflect.field(m, "PI") == Math.PI);
		trace(Reflect.field(Math, "POSITIVE_INFINITY") > 1e300);
		trace(Reflect.field(Math, "NEGATIVE_INFINITY") < -1e300);
		trace(Math.isNaN(Reflect.field(Math, "NaN")));
		trace(Reflect.getProperty(m, "PI") > 3);
		trace(Math.isNaN(Reflect.getProperty(Math, "NaN")));
		trace(Reflect.isFunction(Reflect.field(m, "PI")));
		trace(Reflect.isFunction(Reflect.field(m, "sqrt")));
		trace(Reflect.hasField(m, "PI"));

		// A user class keeps the same reads.
		var a:Dynamic = Animal;
		trace(Reflect.field(a, "count"));
		trace(Reflect.field(a, "label"));
		trace(Reflect.getProperty(a, "count"));
		trace(Reflect.getProperty(a, "computed"));
		Reflect.setField(a, "count", 5);
		trace(Animal.count);
		trace(Reflect.getProperty(a, "computed"));
		trace(Reflect.field(a, "computed"));
		trace(sorted(Type.getClassFields(Config)));

		// Reflect.fields on a class gives the Haxe names of its static members.
		trace(sorted(Reflect.fields(Config)));
		trace(sorted(Reflect.fields(Math)));
		var names = [];
		for (name in sorted(Reflect.fields(Config))) {
			names.push(name + "=" + Reflect.isFunction(Reflect.field(Config, name)));
		}
		trace(names.join(" "));
	}
}

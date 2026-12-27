// Type.typeof for each kind of value, as text and in `switch`. scripts/ci/rails-std-support-smoke.js
// also runs this program in Rails mode, where `HXRuby::ValueType` did not exist (haxe_ruby-jlqg.106).
// So no line here names a ValueType constructor as a value: that reference alone wrote the enum.
enum Shade {
	Plain;
	Named(name:String);
}

typedef Labelled = {
	var label:String;
}

class Box {
	public function new() {}
}

class Main {
	static function kind(value:Dynamic):String {
		return switch (Type.typeof(value)) {
			case TNull: "null";
			case TInt: "int";
			case TFloat: "float";
			case TBool: "bool";
			case TObject: "object";
			case TFunction: "function";
			case TClass(type): "class " + Type.getClassName(type);
			case TEnum(type): "enum " + Type.getEnumName(type);
			case TUnknown: "unknown";
		}
	}

	static function show(name:String, value:Dynamic):Void {
		Sys.println(name + ": " + kind(value) + " " + Std.string(Type.typeof(value)));
	}

	static function main():Void {
		show("null", null);
		show("int", 3);
		show("float", 1.5);
		show("whole float", 2.0);
		show("bool", false);
		show("string", "text");
		show("array", [1, 2]);
		show("object", new Box());
		show("enum value", Plain);
		show("enum value with argument", Named("red"));
		var labelled:Labelled = {label: "x"};
		show("structure", labelled);
		show("static function", kind);
		show("lambda", (n:Int) -> n + 1);
		show("class", Box);
		show("enum", Shade);
		var typeOf = Type.typeof;
		Sys.println("function value: " + Std.string(typeOf("text")));
		Sys.println("index: " + Type.enumIndex(Type.typeof(true)));
	}
}

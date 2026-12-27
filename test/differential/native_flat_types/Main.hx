// `@:native("Step_One")` on compiled types. Ruby names have no `_` here, as for a
// Haxe type with that name: the definition and each use say `StepOne`.

@:native("Step_One")
class First {
	public var count:Int;

	public function new(count:Int) {
		this.count = count;
	}

	public static function make():First {
		return new First(1);
	}
}

class Second extends First {
	public function new() {
		super(5);
	}
}

@:native("Color_Kind")
enum Kind {
	Red;
	Mixed(parts:Int);
}

@:native("Can_Say")
interface CanSay {
	function say():String;
}

class Dog implements CanSay {
	public function new() {}

	public function say():String {
		return "woof";
	}
}

class Main {
	static function parts(kind:Kind):Int {
		return switch (kind) {
			case Red: 0;
			case Mixed(parts): parts;
		}
	}

	static function main() {
		trace(First.make().count);
		trace(new Second().count);
		trace(parts(Red));
		trace(parts(Mixed(3)));
		var speaker:CanSay = new Dog();
		trace(speaker.say());
		trace(Std.isOfType(speaker, CanSay));
		trace(Std.isOfType(new Second(), First));
		trace(Type.getClassName(First));
		trace(Type.getEnumName(Kind));
		trace(Type.getClassName(Type.getClass(First.make())));
		trace(Type.resolveClass("Step_One") == First);
	}
}

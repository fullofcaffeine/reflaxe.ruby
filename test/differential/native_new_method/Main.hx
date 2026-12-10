// A method that `@:native("new")` renames is a method, not the constructor. After typing, Haxe
// stores such a field under the name `new`, which is also the constructor's name. The compiler
// once took the method for the constructor: it emitted the constructor twice (or the method as
// `initialize`) and lost the method body, and a static `new` replaced the instance method. The
// Rails `new` action (`@:native("new") function newAction()`) has this shape. Each method
// must keep its own body, and construction must still call the real constructor.
class WithConstructor {
	public var label:String;

	public function new(label:String) {
		this.label = label;
	}

	@:native("new")
	public function newAction(suffix:String):String {
		return "method new of " + label + suffix;
	}
}

// Without a constructor, Haxe code reaches the instance method through an empty instance.
// The static `new` is a factory, which Ruby allows only here: on a class with a constructor it
// would replace the class method that creates the object, so that compile stops
// (`npm run test:ruby-name-collisions`).
class WithoutConstructor {
	@:native("new")
	public function newAction():String {
		return "instance new";
	}

	@:native("new")
	public static function staticNew():String {
		return "static new";
	}
}

class Main {
	static function main() {
		var made = new WithConstructor("a");
		Sys.println(made.label);
		Sys.println(made.newAction("!"));
		var asValue = made.newAction;
		Sys.println(asValue("?"));
		Sys.println(new WithConstructor("b").newAction(""));
		Sys.println(WithoutConstructor.staticNew());
		Sys.println(Type.createEmptyInstance(WithoutConstructor).newAction());
	}
}

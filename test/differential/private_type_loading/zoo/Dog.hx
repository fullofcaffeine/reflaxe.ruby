package zoo;

private interface Named {
	function name():String;
}

private enum Size {
	Small;
	Large(kilos:Int);
}

private class Tag {
	public final text:String;

	public function new(text:String) {
		this.text = text;
	}
}

// The base class uses its siblings while it loads.
private class Animal implements Named {
	static final tag = new Tag("animal");

	public static final size = Large(4);

	public function new() {}

	public function name():String {
		return tag.text;
	}
}

private class Mammal extends Animal {
	override public function name():String {
		return "mammal " + super.name();
	}
}

class Dog extends Mammal implements Named {
	static final sizes = [Small, Animal.size];

	override public function name():String {
		return "dog " + super.name();
	}

	public static function kinds():String {
		return Std.string(sizes);
	}

	public static function puppyName():String {
		return new Puppy().name();
	}
}

private class Puppy extends Dog {
	override public function name():String {
		return "puppy " + super.name();
	}
}

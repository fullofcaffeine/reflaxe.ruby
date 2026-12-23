package zoo;

class Dog extends Animal {
	public function new() {
		super();
	}

	public static function base():Class<Animal> {
		return Animal;
	}

	public static function mode():Mode {
		return On;
	}
}

private class Animal {
	public function new() {}
}

private enum Mode {
	On;
	Off;
}

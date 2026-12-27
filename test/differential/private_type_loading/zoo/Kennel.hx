package zoo;

private interface Counted {
	function count():Int;
}

private class Register {
	public static function of(value:Counted):String {
		return "counted " + value.count();
	}
}

class Kennel extends House implements Counted {
	static var made = 0;

	final guest:Dog;

	public function new(guest:Dog) {
		super();
		this.guest = guest;
		made++;
	}

	override public function label():String {
		return super.label() + " of " + guest.name();
	}

	public function count():Int {
		return made;
	}

	public static function describe(value:Counted):String {
		return Register.of(value);
	}
}

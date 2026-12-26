// A Ruby module name starts with a capital letter.

@:native("billing::Invoice")
class Invoice {
	public function new() {}
}

class Main {
	static function main() {
		new Invoice();
	}
}

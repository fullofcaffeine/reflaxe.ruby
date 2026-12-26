// Ruby has the module `Process`, so the compiler does not put a new type in it.

@:native("Process::Step")
class Step {
	public function new() {}
}

class Main {
	static function main() {
		new Step();
	}
}

// Checks a subclass of haxe.Exception that has its own constructor arguments and field.
// From the 2026-11-29 runtime review.
class MyErr extends haxe.Exception {
	public var code:Int;

	public function new(m:String, code:Int) {
		super(m);
		this.code = code;
	}
}

class Main {
	static function main() {
		try {
			throw new MyErr("mine", 7);
		} catch (e:MyErr) {
			Sys.println("2:" + e.message + ":" + e.code);
		}
	}
}

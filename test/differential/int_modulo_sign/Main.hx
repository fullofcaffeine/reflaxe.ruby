// Checks the sign of `%` with negative Int and Float operands. Haxe keeps the
// sign of the dividend (-7 % 3 == -1); Ruby's `%` is floor modulo (-7 % 3 == 2).
// The portable profile must match the interpreter. The ruby_first profile keeps
// Ruby's `%` on purpose, so known-differences.json lists it there as intentional.
class Main {
	// Values pass through a call so that Haxe cannot fold the arithmetic at compile time.
	static function int(i:Int):Int
		return i;

	static function float(f:Float):Float
		return f;

	static function main() {
		Sys.println(int(7) % int(3));
		Sys.println(int(-7) % int(3));
		Sys.println(int(7) % int(-3));
		Sys.println(int(-7) % int(-3));
		var n = int(-7);
		n %= 3;
		Sys.println(n);
		// The results are not whole numbers, so Float formatting cannot differ.
		Sys.println(float(-7.5) % float(2.0));
		Sys.println(float(7.5) % float(-2.0));
		Sys.println(float(5.5) % float(2.5));
		// Haxe gives NaN for a Float `%` by zero. Ruby's `%` raises ZeroDivisionError, so
		// ruby_first raises here too.
		try {
			Sys.println(Math.isNaN(float(5.0) % float(0.0)));
		} catch (e:Dynamic) {
			Sys.println("raised");
		}
	}
}

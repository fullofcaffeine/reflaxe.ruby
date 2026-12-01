// Checks that Int arithmetic wraps at 32 bits, as it does on the interpreter
// (2147483647 + 1 == -2147483648). Ruby's Integer has no fixed width, and
// docs/stdlib-ownership.md says that ordinary Haxe Int is not normalized, so
// known-differences.json lists this fixture as intentional for both profiles.
class Main {
	// Values pass through a call so that Haxe cannot fold the arithmetic at compile time.
	static function int(i:Int):Int
		return i;

	static function main() {
		var max = int(2147483647);
		Sys.println(max + 1);
		Sys.println(int(-2147483647) - 2);
		Sys.println(int(65536) * int(65536));
		var a = max;
		a++;
		Sys.println(a);
		var b = max;
		b += 10;
		Sys.println(b);
		var cells = [max];
		cells[0]++;
		Sys.println(cells[0]);
	}
}

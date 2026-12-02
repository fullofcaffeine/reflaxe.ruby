// Checks Int arithmetic past 32 bits. The interpreter wraps it (2147483647 + 1 ==
// -2147483648); Ruby's Integer has no fixed width, and docs/profiles.md says that
// ordinary Haxe Int is not wrapped in either profile, as on Haxe's JS, Python, and PHP
// targets. Std.int does not wrap a large Float, and `>>> 0` gives the unsigned 32-bit
// view. known-differences.json lists this fixture as intentional for both profiles.
class Main {
	// Values pass through a call so that Haxe cannot fold the arithmetic at compile time.
	static function int(i:Int):Int
		return i;

	static function float(f:Float):Float
		return f;

	static function main() {
		var max = int(2147483647);
		Sys.println(max + 1);
		Sys.println(int(-2147483647) - 2);
		Sys.println(int(65536) * int(65536));
		Sys.println(int(100000) * int(100000));
		Sys.println(-int(-2147483648));
		var a = max;
		a++;
		Sys.println(a);
		var b = max;
		b += 10;
		Sys.println(b);
		var c = int(123456789);
		c *= 1000;
		Sys.println(c);
		var cells = [max];
		cells[0]++;
		Sys.println(cells[0]);
		var o = {v: max};
		o.v += 1;
		Sys.println(o.v);
		// Haxe does not fold a constant expression that overflows.
		Sys.println(65536 * 65536);
		Sys.println(0x7FFFFFFF * 2);
		Sys.println(Std.int(float(3000000000.0)));
		Sys.println(Std.int(1e10));
		Sys.println(Std.int(-2147483649.0));
		Sys.println(int(-1) >>> 0);
	}
}

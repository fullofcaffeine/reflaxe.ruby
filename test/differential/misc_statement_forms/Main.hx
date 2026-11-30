// Checks a few statement forms: a hexadecimal literal, unary minus, an if with `continue` in
// the else branch of a one-line for loop, a structure with a quoted key, and a switch with a
// wildcard. From the 2026-11-29 architecture review.
class Main {
	static function f(x:Float):Float
		return x;

	static function main():Void {
		trace(0x7FFFFFFF);
		var neg = -5;
		trace(Std.string(-neg) + (neg < 0 ? "n" : "p"));
		var arr = [3, 1, 2];
		var total = 0;
		for (v in arr)
			if (v > 1)
				total += v
			else
				continue;
		trace(total);
		var o = {a: 1, "weird key": 2};
		trace(Reflect.fields(o).length);
		var k = switch (arr.length) {
			case 3: "three";
			case _: "other";
		};
		trace(k);
	}
}

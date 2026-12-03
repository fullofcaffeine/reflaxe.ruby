// Checks how a Float with a whole-number value prints: 1.0 is "1" from println,
// string concatenation, interpolation, Std.string, and as an Array element
// (docs/profiles.md, "Text Of Values"). The digits of other values and the names
// of NaN and the infinities are checked in area_num_gaps.
class Main {
	// The value passes through a call so that Haxe cannot fold it at compile time.
	static function float(f:Float):Float
		return f;

	static function main() {
		Sys.println(float(1.0));
		Sys.println("" + float(2.0));
		Sys.println('${float(4.0)}');
		Sys.println(Std.string(float(100.0)));
		Sys.println([float(1.0), float(2.5)]);
		Sys.println(float(3.0) * 2);
		var half:Float = float(10.0) / 4;
		Sys.println(half);
		Sys.println(half * 2);
	}
}

// Differential fixture: annotated function literals and an explicit
// `.iterator()` loop inside a function value.
//
// This program was `examples/lambda_values` until that example became a
// language-tour entry with inferred types and a plain `for (value in values)`.
// It stays here so that the two shapes it pinned keep an owner:
// - `function(x:Int):Int { return ...; }` lowers to a one-line Ruby lambda;
// - a multi-statement function value lowers to `->(values) do ... end`, and
//   `for (value in values.iterator())` on an Array lowers to an index loop
//   over the array, with no iterator object.
// The differential lane checks the behavior against the Haxe interpreter under
// both profiles; the `lambda_explicit_iterator` snapshot pins the Ruby shape.
class Main {
	static function main():Void {
		var addOne = function(x:Int):Int {
			return x + 1;
		};
		Sys.println(addOne(2));

		var sum = function(values:Array<Int>):Int {
			var total = 0;
			for (value in values.iterator()) {
				total += value;
			}
			return total;
		};
		Sys.println(sum([1, 2, 3]));
	}
}

// Language tour: function values.
//
// Demonstrates: Haxe function literals lowered to Ruby callable values, with
// the types inferred instead of written.
// Mistake prevented: a call with the wrong argument type.
// In plain Ruby (general knowledge): `add_one.call("2")` raises `TypeError`
// when the line runs.
// Type safety: `addOne` declares only its parameter; the compiler infers the
// `Int` return. `twice` declares nothing: `x * 2` makes `x` an `Int`, so
// `twice` is also `(x:Int) -> Int`. `values` is an `Array<Int>` and `value` is
// an `Int`, again without an annotation. A wrong argument or a wrong use of
// the result fails before Ruby is emitted.
// Try it: change `addOne(2)` to `addOne("2")` -> String should be Int
// IntelliSense: editors should show `addOne` and `twice` as `(x:Int) -> Int`,
// `values` as `Array<Int>`, and `value` as `Int` inside the loop.
// Ruby output: Ruby lambdas (`->(x) { ... }`) called with `.call`, and an
// index loop over the array.
class Main {
	static function main():Void {
		var addOne = (x:Int) -> x + 1;
		Sys.println(addOne(2));

		var twice = x -> x * 2;
		var values = [1, 2, 3];
		var total = 0;
		for (value in values) {
			total += twice(addOne(value));
		}
		Sys.println(total);
	}
}

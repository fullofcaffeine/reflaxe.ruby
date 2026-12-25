// `<`, `<=`, `>`, and `>=` on operands without a static type. Ruby raises for null,
// a Bool, a structure, and two values of different kinds. The interpreter finds
// them unordered, so each operator is false; a value is equal to itself, and
// false comes before true.
class Main {
	static function main() {
		var values:Array<{name:String, value:Dynamic}> = [
			{name: "one", value: 1},
			{name: "half", value: 0.5},
			{name: "nan", value: Math.NaN},
			{name: "a", value: "a"},
			{name: "b", value: "b"},
			{name: "null", value: null},
			{name: "true", value: true},
			{name: "false", value: false},
			{name: "array", value: [1]},
			{name: "other array", value: [2]},
			{name: "structure", value: {a: 1}}
		];
		for (left in values) {
			for (right in values) {
				var a = left.value;
				var b = right.value;
				Sys.println([left.name, right.name, bit(a < b), bit(a <= b), bit(a > b), bit(a >= b)].join(" "));
			}
		}
		var parsed = haxe.Json.parse('{"count":null,"age":20,"name":"x"}');
		Sys.println(parsed.count > 1);
		Sys.println(parsed.age >= 18);
		var declared:Dynamic = parsed;
		if (declared.count > 1) {
			Sys.println("many");
		} else {
			Sys.println("few");
		}
		Sys.println(declared.name < "y");
		Sys.println(!(declared.count < 1));
	}

	static function bit(value:Bool):String {
		return value ? "1" : "0";
	}
}

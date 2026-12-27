// A number such as `1.0` in JSON is a Float, also where the program declares an
// Int. Ruby Hash keeps 1.0 and 1 as different keys, so a Map<Int, T> did not find
// the entry, and Array#join printed `1.0`. An unchecked cast and a quotient give
// such a value too. Array indexes, `switch`, and `==` are checked with it.
class Main {
	static function check(name:String, value:Void->Dynamic) {
		var text = try Std.string(value()) catch (e:Dynamic) "error";
		Sys.println(name + ": " + text);
	}

	static function word(value:Int):String {
		return switch (value) {
			case 1: "one";
			case 2 | 3: "few";
			default: "many";
		}
	}

	static function main() {
		var o:{id:Int, xs:Array<Int>, f:Float} = haxe.Json.parse('{"id":1.0,"xs":[1.0,2e0,3],"f":2.0}');
		var names:Map<Int, String> = [1 => "a", 2 => "b"];
		check("get", () -> names[o.id]);
		check("get element", () -> names[o.xs[1]]);
		check("get integer", () -> names[o.xs[2]]);
		check("exists", () -> names.exists(o.id));
		check("remove", () -> {
			var copy = names.copy();
			[Std.string(copy.remove(o.id)), Std.string(copy.exists(1))].join(",");
		});
		check("set", () -> {
			var copy = names.copy();
			copy[o.id] = "z";
			copy[1] + [for (key in copy.keys()) key].length;
		});
		check("literal", () -> {
			var made = [o.id => "x"];
			made[1];
		});
		check("cast", () -> {
			var key:Int = cast 2.0;
			names[key];
		});
		check("quotient", () -> {
			var half:Dynamic = o.f / 2;
			var key:Int = half;
			names[key];
		});
		check("index", () -> [10, 20, 30][o.id]);
		check("equal", () -> o.id == 1);
		check("indexOf", () -> [5, 1].indexOf(o.id));
		check("isOfType", () -> Std.isOfType(o.id, Int));
		check("range", () -> {
			var sum = 0;
			for (i in 0...o.xs[1])
				sum += i;
			sum;
		});
		check("join", () -> o.xs.join(","));
		var copied = o.xs;
		check("join local", () -> copied.join("-"));
		check("text", () -> "" + o.id);
		check("json", () -> haxe.Json.stringify(o.xs));

		var text = new StringBuf();
		text.addChar(haxe.Json.parse("65.0"));
		text.addChar(0x20AC);
		Sys.println(text.toString());
	}
}

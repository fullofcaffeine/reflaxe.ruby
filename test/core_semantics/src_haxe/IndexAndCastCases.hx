/**
	A negative array index and a checked cast must keep their Haxe results.

	RubyHx used to emit plain `array[index]` everywhere, so a negative read gave
	the element counted from the end and a negative write replaced it; Haxe gives
	null and throws. `cast(value, Type)` used to give the value back for any
	type; Haxe throws "Class cast error".

	The snapshot also pins where the generated Ruby stays plain: an index the
	compiler can prove is not negative (a literal, a loop counter, a length, and
	`array[array.length - 1]`), and a cast to a class the static type already has.

	A Dynamic receiver passes itself to the write guard, because only an Array
	refuses the index. A field path is repeated; a call is bound to a local.
**/
class IndexAndCastCases {
	var items:Array<String> = ["a", "b"];
	var loose:Dynamic = [1, 2];

	function new() {}

	function at(index:Int):Null<String> {
		return items[index];
	}

	function last():Null<String> {
		return items[items.length - 1];
	}

	function put(index:Int, item:String):Void {
		items[index] = item;
	}

	static function offset():Int {
		return Std.parseInt("-1");
	}

	static function same(holder:IndexAndCastCases):IndexAndCastCases {
		return holder;
	}

	static function attempt(label:String, action:Void->String):Void {
		try {
			Sys.println('$label: ${action()}');
		} catch (error:String) {
			Sys.println('$label threw: $error');
		}
	}

	public static function run():Void {
		var values = [10, 20, 30];
		var total = 0;
		for (index in 0...values.length) {
			total += values[index];
		}
		var position = 0;
		while (position < values.length) {
			total += values[position];
			position += 2;
		}
		Sys.println('index proved: total=$total first=${values[0]} past=${values[values.length]}');

		var negative = offset();
		Sys.println('index read: local=${values[negative]} call=${values[offset()]} literal=${values[-2]}');

		var holder = new IndexAndCastCases();
		Sys.println('index field: at=${holder.at(negative)} at1=${holder.at(1)} last=${holder.last()}');

		attempt("index write", () -> {
			values[negative] = 1;
			"stored";
		});
		attempt("index compound", () -> {
			values[negative] += 1;
			"stored";
		});
		attempt("index step", () -> {
			values[offset()]++;
			"stored";
		});
		attempt("index field write", () -> {
			holder.put(negative, "z");
			"stored";
		});
		attempt("index dynamic field write", () -> {
			holder.loose[negative] = 1;
			"stored";
		});
		attempt("index dynamic call write", () -> {
			same(holder).loose[offset()] = 1;
			"stored";
		});
		holder.put(1, "z");
		values[negative + 2] += 5;
		Sys.println('index kept: ${values.join(",")} ${holder.items.join(",")}');

		var text:Dynamic = "text";
		var number:Dynamic = 7;
		var same:IndexAndCastCases = holder;
		attempt("cast string", () -> cast(text, String));
		attempt("cast int", () -> "" + (cast(number, Int) + 1));
		attempt("cast null", () -> "" + cast(null, IndexAndCastCases));
		attempt("cast same class", () -> cast(same, IndexAndCastCases).items[0]);
		attempt("cast wrong primitive", () -> "" + cast(text, Int));
		attempt("cast wrong class", () -> cast(text, IndexAndCastCases).items[0]);
	}
}

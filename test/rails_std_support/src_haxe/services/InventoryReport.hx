package services;

import haxe.ds.List;
import haxe.ds.Option;

typedef InventorySummary = {
	var count:Int;
	var total:Int;
}

// A Rails helper class that uses Haxe std types with no native Ruby lowering.
//
// Each call below reaches Ruby as a reference to a compiled std constant:
// `Haxe::Ds::List`, `Lambda`, `Haxe::Json`, `Haxe::Ds::StringMap`,
// `Haxe::Ds::Option`, `HxMath`, and `HxDate`. Rails mode must write those
// types (and the types they use) or the first call raises
// `uninitialized constant`.
// Haxe `Math` and `Date` reach Rails output as `HxMath` and `HxDate`: a std
// file must never reopen Ruby's own `Math` or `Date` inside a Rails process.
// `StringTools.trim` and `Std.string` lower to plain Ruby, so `StringTools`
// and `Std` must stay out of the output.
class InventoryReport {
	// Rails must load the callback modules and the IO carrier used only by File.read.
	public static function hasContent(path:String):Bool {
		var exists = sys.FileSystem.exists;
		var stat = sys.FileSystem.stat;
		var read = sys.io.File.read;
		if (!exists(path) || stat(path).size == 0)
			return false;
		var input = read(path);
		var first = input.readByte();
		input.close();
		return first >= 0;
	}

	public static function summarize(quantities:Array<Int>):String {
		var list = new List<Int>();
		for (quantity in quantities) {
			list.add(quantity);
		}
		var total = Lambda.fold(list, (quantity, sum) -> sum + quantity, 0);
		var summary:InventorySummary = {count: Lambda.count(list), total: total};
		return haxe.Json.stringify(summary);
	}

	public static function totalFromJson(json:String):Int {
		var summary:InventorySummary = haxe.Json.parse(json);
		return summary.total;
	}

	public static function stockByName(names:Array<String>):String {
		var stock = new Map<String, Int>();
		for (name in names) {
			var key = StringTools.trim(name);
			stock.set(key, stock.exists(key) ? stock.get(key) + 1 : 1);
		}
		var keys = [for (key in stock.keys()) key];
		keys.sort(Reflect.compare);
		return [for (key in keys) key + "=" + Std.string(stock.get(key))].join(",");
	}

	public static function firstLarge(quantities:Array<Int>, limit:Int):Option<Int> {
		for (quantity in quantities) {
			if (quantity > limit) {
				return Some(quantity);
			}
		}
		return None;
	}

	public static function describe(found:Option<Int>):String {
		return switch (found) {
			case Some(quantity): "large:" + quantity;
			case None: "none";
		}
	}

	/** `length` is `String#length` in Ruby. The search in a `UnicodeString` needs the compiled std type. **/
	public static function initialAndLength(name:UnicodeString):String {
		return name.charAt(0) + name.length + name.indexOf(name.charAt(1));
	}

	public static function average(quantities:Array<Int>):Int {
		var total = Lambda.fold(quantities, (quantity, sum) -> sum + quantity, 0);
		return Math.floor(total / quantities.length);
	}

	public static function rootOfNegative():Float {
		// Haxe semantics: NaN. Ruby's own `Math.sqrt(-1.0)` raises.
		return Math.sqrt(-1.0);
	}

	public static function countedYear():Int {
		return new Date(2024, 0, 15, 0, 0, 0).getFullYear();
	}

	/** The type `Int` as a value: Rails mode writes the module `Int` for it, and no module for an abstract that is only a static type. **/
	public static function isCount<T>(value:T):Bool {
		return Std.isOfType(value, Int);
	}
}

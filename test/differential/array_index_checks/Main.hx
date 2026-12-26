// The compiler leaves out the check of a negative index when a condition on the
// way proves that the index is not negative. Each `trap` function changes the
// index after such a condition, so it must still read null.
class Main {
	static final items = ["a", "b", "c"];

	static function reversed():String {
		var out = "";
		var i = items.length - 1;
		while (i >= 0) {
			out += items[i];
			i--;
		}
		return out;
	}

	static function countdown():String {
		var out = "";
		var i = items.length;
		while (i-- > 0) {
			out += items[i];
		}
		var j = items.length;
		while (--j >= 0) {
			out += items[j];
		}
		return out;
	}

	static function insertionSort(values:Array<Int>):Array<Int> {
		for (start in 1...values.length) {
			var value = values[start];
			var i = start - 1;
			while (i >= 0 && values[i] > value) {
				values[i + 1] = values[i];
				i--;
			}
			values[i + 1] = value;
		}
		return values;
	}

	static function find(name:String):Null<String> {
		var i = items.indexOf(name);
		if (i == -1) {
			return "none";
		}
		return items[i];
	}

	static function replace(name:String, by:String):Array<String> {
		var copy = items.copy();
		var i = copy.indexOf(name);
		if (i != -1) {
			copy[i] = by;
		}
		return copy;
	}

	static function trapWriteAfterCheck(i:Int):Null<String> {
		if (i >= 0) {
			i -= 3;
			return items[i];
		}
		return "negative";
	}

	static function trapWriteInLoop():Array<Null<String>> {
		var seen = [];
		var i = 1;
		while (i >= 0) {
			seen.push(items[i]);
			i -= 2;
			seen.push(items[i]);
		}
		return seen;
	}

	static function trapEarlierTurn(i:Int):Array<Null<String>> {
		var seen = [];
		if (i < 0) {
			return seen;
		}
		var turns = 0;
		while (turns < 2) {
			seen.push(items[i]);
			i = -1;
			turns++;
		}
		return seen;
	}

	static function trapCondition(i:Int):Null<String> {
		return i >= 0 && (i = -2) < 0 ? items[i] : "no";
	}

	static function trapBranch(i:Int, change:Bool):Null<String> {
		if (i < 0) {
			return "negative";
		}
		if (change) {
			i = -1;
		}
		return items[i];
	}

	static function trapSwitch(i:Int, kind:Int):Null<String> {
		if (i < 0) {
			return "negative";
		}
		switch (kind) {
			case 0:
				i = -1;
			case _:
		}
		return items[i];
	}

	static function trapElse(i:Int):Null<String> {
		if (i < 0) {
			return "negative";
		} else {
			i = -1;
		}
		return items[i];
	}

	static function trapClosure(i:Int):Null<String> {
		var change = () -> i = -1;
		if (i >= 0) {
			change();
			return items[i];
		}
		return "negative";
	}

	static function trapLaterCall(i:Int):Null<String> {
		var read = null;
		if (i >= 0) {
			read = () -> items[i];
		}
		i = -1;
		return read == null ? "negative" : read();
	}

	static function trapSearchSum(name:String):Null<String> {
		var i = items.indexOf(name);
		i += -1;
		return i != -1 ? items[i] : "first";
	}

	static function trapSearchReplaced(name:String):Null<String> {
		var i = items.indexOf(name);
		if (i == -1) {
			i = -2;
		}
		return i != -1 ? items[i] : "none";
	}

	static function trapNotMinusOne(i:Int):Null<String> {
		return i != -1 ? items[i] : "minus one";
	}

	static function trapTry(i:Int):Null<String> {
		if (i < 0) {
			return "negative";
		}
		try {
			i = -1;
			throw "stop";
		} catch (e:String) {
			return items[i];
		}
	}

	static function trapArguments(i:Int):Array<Null<String>> {
		if (i < 0) {
			return [];
		}
		return [items[i], items[i -= 3], items[i]];
	}

	static function trapPostfix(i:Int):Array<Null<String>> {
		var seen = [];
		while (i-- != 0) {
			seen.push(items[i]);
			if (seen.length > 1) {
				i = -5;
				seen.push(items[i]);
				break;
			}
		}
		return seen;
	}

	static function trapWrite(i:Int):String {
		var copy = items.copy();
		if (i < 0) {
			return "negative";
		}
		i--;
		return try {
			copy[i] = "x";
			copy.join("");
		} catch (e:Dynamic) {
			"refused";
		}
	}

	static function main() {
		Sys.println(reversed() + " " + countdown() + " " + insertionSort([3, 1, 2, 0]).join(""));
		Sys.println(find("b") + " " + find("z") + " " + replace("c", "x").join("") + " " + replace("z", "x").join(""));
		Sys.println([
			trapWriteAfterCheck(2),
			trapCondition(1),
			trapBranch(1, true),
			trapBranch(1, false)
		]);
		Sys.println([
			trapSwitch(1, 0),
			trapSwitch(1, 1),
			trapElse(2),
			trapClosure(1),
			trapLaterCall(1)
		]);
		Sys.println([
			trapSearchSum("z"),
			trapSearchSum("b"),
			trapSearchReplaced("z"),
			trapSearchReplaced("b")
		]);
		Sys.println([trapNotMinusOne(-2), trapNotMinusOne(1), trapTry(1)]);
		Sys.println(trapWriteInLoop());
		Sys.println(trapEarlierTurn(2));
		Sys.println(trapArguments(2));
		Sys.println(trapPostfix(2));
		Sys.println(trapWrite(0) + " " + trapWrite(1));
	}
}

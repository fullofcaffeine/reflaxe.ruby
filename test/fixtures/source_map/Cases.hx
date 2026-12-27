enum Choice {
	One;
	Two(size:Int);
}

class Cases {
	final limit:Int;

	public var name(default, set):String = "case";

	public function new(limit:Int) {
		this.limit = limit;
	}

	public static function initialize():Void {
		throw "static"; // raise:static
	}

	public static inline function inlined(value:Int):Int {
		if (value > 0) {
			throw "inline";
		}
		return value;
	}

	function set_name(value:String):String {
		if (value == "") {
			throw "property"; // raise:property
		}
		return name = value;
	}

	public function method():Void {
		var text = "a";

		throw new haxe.Exception(text); // raise:method
	}

	public function lambda(values:Array<Int>):Array<Int> {
		return values.map(value -> { // at:lambda
			var next = value + 1;
			if (next == 3) {
				throw "lambda"; // raise:lambda
			}
			return next;
		});
	}

	// Ruby has one line for the whole expression, and names the start of it.
	public function multiline():Int {
		var total = limit // at:multiline
			+ limit * 2 + boom("multiline");
		return total;
	}

	public function argument():Void {
		// at:argument:+1
		show(["first", boom("argument") + ""]);
	}

	function show(texts:Array<String>):Void {
		Sys.println(texts.length);
	}

	function boom(reason:String):Int {
		throw reason; // raise:multiline raise:argument raise:value raise:comprehension raise:default
	}

	// The macro names no place, so the code belongs to the call.
	public function macroCallSite():Void {
		var before = limit;
		Built.failHere(); // raise:local
		show([before + ""]);
	}

	// `macro` code keeps the lines of the macro.
	public function macroBuilt():Void {
		Built.fail();
	}

	// A library is not in the map. The first place is the call of it.
	public function library():Void {
		var text = "{";
		haxe.Json.parse(text); // raise:library
	}

	public function forLoop():Void {
		for (value in [1, 2, 3].filter(value -> value > 1)) {
			var half = value / 2;
			if (half > 1)
				throw "for"; // raise:for
		}
	}

	public function rangeLoop():Void {
		for (index in 0...limit) {
			if (index == 1) {
				throw "range"; // raise:range
			}
		}
	}

	public function whileLoop():Void {
		var left = limit;
		while (left > 0) {
			left--;
			if (left == 0) {
				throw "while"; // raise:while
			}
		}
	}

	public function switchArm(choice:Choice):Void {
		switch choice {
			case One:
				show([]);
			case Two(size):
				var twice = size * 2;
				throw "switch " + twice; // raise:switch
		}
	}

	public function switchValue(number:Int):Int {
		var result = switch number {
			case 1: 1;
			case 3:
				var more = number + 1;
				boom("value") + more; // at:value
			case _: 0;
		};
		return result;
	}

	// A rethrow keeps the first place, as a Ruby backtrace does.
	public function rethrow():Void {
		try {
			throw new haxe.Exception("rethrow"); // raise:rethrow
		} catch (error:haxe.Exception) {
			throw error;
		}
	}

	public function closure():Void->Void {
		var count = limit;
		return () -> {
			count++;
			throw "closure"; // raise:closure
		};
	}

	public function manyDefaults(?size:Int):Int {
		var used = size ?? boom("default"); // at:default
		return used;
	}

	public function comprehension():Array<Int> {
		return [
			for (index in 0...limit)
				index + boom("comprehension") // at:comprehension
		];
	}

	public function ternary(value:Int):Int {
		return value == 0 ? 1 : throw "ternary"; // raise:ternary
	}
}

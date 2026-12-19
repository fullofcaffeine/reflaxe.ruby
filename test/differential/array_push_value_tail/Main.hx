// Differential fixture: Array.push whose value is used, and push whose value is discarded.
//
// Haxe types `push` as returning the new length; Ruby's `push` returns the Array. The value form is
// therefore `array.push(x).length`, and a statement drops the `length` read. A Ruby body yields its
// last statement, so a push that gives a used block, `if`, `switch`, or `try` its value must keep
// the read even though it is lowered as a statement (`RubyValueTailLowering`). Every other push
// whose value nothing reads prints Ruby's plain `push`. The `array_push_value_tail` snapshot pins
// that shape. For beads haxe_ruby-xq5l.14 and haxe_ruby-d4ue.4.
class Main {
	static var log:Array<Int> = [];

	// The tail of a Void function: the value is discarded.
	static function record(value:Int):Void {
		log.push(value);
	}

	// The tail of an Int function: Haxe returns the new length.
	static function recordCount(value:Int):Int {
		return log.push(value);
	}

	static function runVoid(f:Int->Void):Void {
		f(1);
	}

	static function runInt(f:Int->Int):Int {
		return f(2);
	}

	// A used block whose last statement is a push: the block yields the new length.
	static function blockValue():Int {
		var count = {
			log.push(10);
			log.push(11);
		};
		return count;
	}

	// The branches of a used `if` are blocks that end in a push.
	static function ifValue(flag:Bool):Int {
		return if (flag) {
			log.push(20);
		} else {
			log.push(21);
			log.push(22);
		};
	}

	// A statement-shaped `if` is the last statement of a used block.
	static function ifInBlock(flag:Bool):Int {
		var count = {
			Sys.println("if in block " + flag);
			if (flag)
				log.push(30)
			else {
				log.push(31);
				log.push(32);
			}
		};
		return count;
	}

	// A `switch` gives a used block its value through each arm.
	static function switchValue(kind:Int):Int {
		var count = {
			Sys.println("switch " + kind);
			switch (kind) {
				case 1: log.push(40);
				case 2: {
						log.push(41);
						log.push(42);
					}
				default: log.push(43);
			}
		};
		return count;
	}

	// A `try` and its `catch` give a used value through their last statements.
	static function tryValue(fail:Bool):Int {
		return try {
			log.push(50);
			if (fail)
				throw "stop";
			log.push(51);
		} catch (e:String) {
			log.push(52);
		};
	}

	// An unchecked cast around the tail keeps the value.
	static function castValue():Int {
		var count:Int = {
			Sys.println("cast");
			cast log.push(60);
		};
		return count;
	}

	static function main() {
		// Statement position, also inside parentheses: the length is not read.
		log.push(1);
		(log.push(2));
		record(3);
		Sys.println("statements " + log.join(","));

		Sys.println("return " + recordCount(4));
		Sys.println("chained " + (log.push(5) + 1));
		var length = log.push(6);
		Sys.println("assigned " + length);

		// Lambdas: Int->Void discards the value, Int->Int uses it.
		runVoid(x -> log.push(x));
		runVoid(function(x) {
			log.push(x);
		});
		Sys.println("lambda value " + runInt(x -> log.push(x)));
		Sys.println("lambda block " + runInt(x -> {
			log.push(x);
			log.push(x * 10);
		}));
		var counts = [7, 8].map(x -> {
			log.push(x);
			log.push(x + 100);
		});
		Sys.println("map " + counts.join(","));

		Sys.println("block " + blockValue());
		Sys.println("if " + ifValue(true) + " " + ifValue(false));
		Sys.println("if in block " + ifInBlock(true) + " " + ifInBlock(false));
		Sys.println("switch " + switchValue(1) + " " + switchValue(2) + " " + switchValue(3));
		Sys.println("try " + tryValue(false) + " " + tryValue(true));
		Sys.println("cast " + castValue());

		// A loop body discards every push, its last one included.
		var values = [70, 71];
		for (value in values) {
			log.push(value);
			log.push(value + 1);
		}
		Sys.println("total " + log.length);
	}
}

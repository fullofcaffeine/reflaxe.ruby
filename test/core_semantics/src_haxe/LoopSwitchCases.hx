/**
	Loops whose body holds a `switch` that uses `break`, `continue`, or `return`.

	Haxe wraps such a loop in `@:loopLabel` metadata so that targets with a
	`switch` statement can tell a loop exit from a case exit. RubyHx did not look
	through that wrapper in statement position, so the loop reached value lowering
	and the build stopped with "TWhile in value position". Ruby `case` has no
	fall-through, so `break` and `next` inside `when` already address the loop.
**/
class LoopSwitchCases {
	static function collect(values:Array<Int>):Array<Int> {
		var seen:Array<Int> = [];
		for (value in values) {
			switch (value) {
				case 3:
					break;
				case 2:
					continue;
				default:
					seen.push(value);
			}
			seen.push(-1);
		}
		return seen;
	}

	static function firstMatch(limit:Int):String {
		for (index in 0...limit) {
			switch (index) {
				case 2:
					return "two";
				default:
			}
		}
		return "end";
	}

	static function countdown(limit:Int):String {
		var index = 0;
		var trail = "";
		while (index < limit) {
			index++;
			switch (index) {
				case 4:
					break;
				case 1:
					continue;
				default:
			}
			trail += index;
		}
		return trail;
	}

	/** A branch that leaves the function may stand where a value is expected. **/
	static function orDefault(input:Null<String>):String {
		var text = if (input == null) return "missing" else input;
		return text + "!";
	}

	public static function run():Void {
		Sys.println('loop switch break/continue: ${collect([1, 2, 3, 4])}');
		Sys.println('loop switch return: ${firstMatch(3)} ${firstMatch(2)} ${firstMatch(8)}');
		Sys.println('while switch: ${countdown(3)} ${countdown(8)}');
		Sys.println('diverging branch value: ${orDefault(null)} ${orDefault("given")}');
	}
}

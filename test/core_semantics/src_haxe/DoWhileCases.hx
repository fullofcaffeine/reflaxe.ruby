/**
	`do { } while (cond)` must run the body before the first test.

	RubyHx used to emit a plain `while`, so a loop whose condition starts false
	never ran. `continue` must also re-evaluate the condition, which is why the
	lowering is `begin ... end while cond` and not `loop do ... break unless`.
**/
class DoWhileCases {
	public static function run():Void {
		var start = Std.parseInt("10");
		var index = start;
		var passes = 0;
		do {
			index++;
			passes++;
		} while (index < 5);
		Sys.println('do-while false first: index=$index passes=$passes');

		var pending:Array<Int> = [];
		var log = "";
		do {
			log += "body";
		} while (pending.length > 0);
		Sys.println('do-while empty queue: $log');

		var step = 0;
		do {
			step++;
			if (step == 2) {
				continue;
			}
			if (step > 3) {
				break;
			}
		} while (step < start);
		Sys.println('do-while break: step=$step');

		// `continue` jumps to the condition, so its side effect runs every pass.
		var checks = 0;
		var bodies = 0;
		do {
			bodies++;
			continue;
		} while (checks++ < 2);
		Sys.println('do-while continue: bodies=$bodies checks=$checks');
	}
}

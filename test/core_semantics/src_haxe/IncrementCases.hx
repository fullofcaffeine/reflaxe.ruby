/** Field holder whose reads and writes go through a counted accessor call. **/
class IncrementBox {
	public var count:Int = 0;
	public var items:Array<Int> = [0, 0];

	public function new() {}
}

/**
	`++`/`--` must evaluate the receiver and the index of its target one time.

	RubyHx used to paste the target text up to three times, so `values[next()]++`
	called `next()` three times, `values[cursor++]++` moved `cursor` by three, and
	a postfix on `box().count` returned the new value. Targets that are not safe
	to repeat are now bound to compiler locals first. Plain locals and fields of
	locals keep the direct form.
**/
class IncrementCases {
	static var calls = 0;
	static var holder = new IncrementBox();

	static function nextIndex():Int {
		calls++;
		return 0;
	}

	static function box():IncrementBox {
		calls++;
		return holder;
	}

	public static function run():Void {
		var values = [10, 20, 30];
		var old = values[nextIndex()]++;
		Sys.println('postfix index call: old=$old values=$values calls=$calls');

		calls = 0;
		var now = ++values[nextIndex()];
		Sys.println('prefix index call: now=$now values=$values calls=$calls');

		calls = 0;
		values[nextIndex()]--;
		Sys.println('statement index call: values=$values calls=$calls');

		var cursor = 0;
		old = values[cursor++]++;
		Sys.println('postfix index step: old=$old cursor=$cursor values=$values');
		values[cursor++]--;
		now = --values[cursor++];
		Sys.println('index steps: now=$now cursor=$cursor values=$values');

		calls = 0;
		box().count++;
		Sys.println('statement field call: count=${holder.count} calls=$calls');
		old = box().count++;
		now = --box().count;
		Sys.println('value field call: old=$old now=$now count=${holder.count} calls=$calls');

		calls = 0;
		old = box().items[nextIndex()]++;
		Sys.println('postfix nested call: old=$old items=${holder.items} calls=$calls');

		// Targets that are safe to repeat keep the direct Ruby form.
		var local = 5;
		var mixed = local++ * 2 + local;
		holder.count++;
		old = holder.count--;
		var ratio = 1.5;
		var before = ratio++;
		Sys.println('direct forms: mixed=$mixed local=$local old=$old count=${holder.count} before=$before ratio=$ratio');
	}
}

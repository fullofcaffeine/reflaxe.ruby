/** Operations stored as function values in an anonymous structure. **/
typedef CounterOps = {
	var inc:Void->Int;
	var add:Int->Int;
}

/** Holder with function-typed variables, as opposed to methods. **/
class FunctionFieldHolder {
	public static var triple:Int->Int = value -> value * 3;

	public var callback:Int->Int;

	public function new() {
		callback = value -> value + 1;
	}

	public function runTwice(value:Int):Int {
		return callback(value) + this.callback(value);
	}
}

/**
	Calling a function stored in a variable field must call the stored value.

	A `var` field of function type holds a Ruby lambda, and an anonymous
	structure is a Ruby Hash. RubyHx used to emit a method call for both
	(`holder.callback(2)`, `ops.inc()`), which called the attribute reader with
	arguments or looked for a method on the Hash. Such callees now read the field
	value and use `.call(...)`.
**/
class FunctionFieldCases {
	static function makeOps():CounterOps {
		var total = 0;
		return {
			inc: () -> ++total,
			add: amount -> total += amount
		};
	}

	static function applyTo(ops:{var twice:Int->Int;}, value:Int):Int {
		return ops.twice(value);
	}

	public static function run():Void {
		var ops = makeOps();
		Sys.println('anonymous field call: ${ops.inc()} ${ops.add(5)}');
		var inferred = {plusOne: (value:Int) -> value + 1};
		Sys.println('inferred field call: ${inferred.plusOne(2)} ${applyTo({twice: value -> value * 2}, 3)}');
		var nested = {inner: {label: () -> "deep"}};
		Sys.println('nested field call: ${nested.inner.label()}');

		var holder = new FunctionFieldHolder();
		Sys.println('instance variable call: ${holder.callback(2)} ${holder.runTwice(2)}');
		Sys.println('static variable call: ${FunctionFieldHolder.triple(2)}');
		holder.callback = value -> value - 1;
		Sys.println('reassigned variable call: ${holder.callback(2)}');
	}
}

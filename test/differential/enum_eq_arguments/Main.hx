// `Type.enumEq` looks inside enum arguments and compares every other argument
// as `==` does: an array or a structure is equal only to itself.
class Box {
	public var v:Int;

	public function new(v:Int) {
		this.v = v;
	}
}

enum Value {
	Nothing;
	Any(value:Dynamic);
	Pair(inner:Value, count:Int);
	Items(items:Array<Int>);
	Record(record:{v:Int});
	Boxed(box:Box);
	Text(text:String);
	Number(number:Float);
	Call(call:Void->Int);
	Table(table:Map<String, Int>);
}

enum Other {
	Nothing;
	Any(value:Dynamic);
}

class Main {
	static function p(label:String, result:Bool):Void
		Sys.println(label + "=" + result);

	static function main() {
		var items = [1];
		var record = {v: 1};
		var call = () -> 1;
		p("array content", Type.enumEq(Items([1]), Items([1])));
		p("array same", Type.enumEq(Items(items), Items(items)));
		p("structure content", Type.enumEq(Record({v: 1}), Record({v: 1})));
		p("structure same", Type.enumEq(Record(record), Record(record)));
		p("map content", Type.enumEq(Table(["a" => 1]), Table(["a" => 1])));
		p("object content", Type.enumEq(Boxed(new Box(1)), Boxed(new Box(1))));
		p("nested enum", Type.enumEq(Pair(Pair(Nothing, 1), 2), Pair(Pair(Nothing, 1), 2)));
		p("nested enum differs", Type.enumEq(Pair(Pair(Nothing, 1), 2), Pair(Pair(Nothing, 3), 2)));
		p("nested array content", Type.enumEq(Pair(Items([1]), 2), Pair(Items([1]), 2)));
		p("nested array same", Type.enumEq(Pair(Items(items), 2), Pair(Items(items), 2)));
		p("dynamic array content", Type.enumEq(Value.Any([1]), Value.Any([1])));
		p("dynamic enum", Type.enumEq(Value.Any(Items(items)), Value.Any(Items(items))));
		p("dynamic text", Type.enumEq(Value.Any("x"), Value.Any("x")));
		p("dynamic int and float", Type.enumEq(Value.Any(1), Value.Any(1.0)));
		p("dynamic null", Type.enumEq(Value.Any(null), Value.Any(null)));
		p("text", Type.enumEq(Text("a" + Std.string(1)), Text("a1")));
		p("nan", Type.enumEq(Number(Math.NaN), Number(Math.NaN)));
		var nan = Number(Math.NaN);
		p("one value with nan", Type.enumEq(nan, nan));
		p("function same", Type.enumEq(Call(call), Call(call)));
		p("function other", Type.enumEq(Call(() -> 1), Call(() -> 1)));
		p("other constructor", Type.enumEq(Text("a"), Value.Any("a")));
		p("other enum", Type.enumEq((cast Value.Any(1) : Value), (cast Other.Any(1) : Value)));
		p("no argument", Type.enumEq(Value.Nothing, Value.Nothing));
		p("nulls", Type.enumEq(null, null));
		p("null right", Type.enumEq(Value.Nothing, null));
		p("null left", Type.enumEq(null, Value.Nothing));
		var function_ = Type.enumEq;
		p("function value", function_(Items([1]), Items([1])));
	}
}

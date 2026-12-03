// Checks the checked cast `cast(value, Type)` and array reads and writes at a
// negative or past-the-end index. Haxe throws "Class cast error" for a value
// of another type, gives null for a negative read, and throws "Negative array
// index" for a negative write; Ruby has no cast and counts a negative index
// from the end. From the 2026-11-29 compiler review (COR-16).
interface Named {
	function name():String;
}

class Base {
	public function new() {}
}

class Sub extends Base implements Named {
	public var y = "y";

	public function name():String {
		return "sub";
	}
}

class Other {
	public function new() {}
}

enum Color {
	Red;
	Rgb(r:Int);
}

enum Shape {
	Circle;
}

class Stack {
	var items:Array<String> = [];
	var top = -1;

	public function new() {}

	public function push(item:String):Void {
		items.push(item);
	}

	public function last():Null<String> {
		return items[items.length - 1];
	}

	public function at(index:Int):Null<String> {
		return items[index];
	}

	public function atTop():Null<String> {
		return items[top];
	}

	public function put(index:Int, item:String):Void {
		items[index] = item;
	}

	public function all():String {
		return items.join(",");
	}
}

// A Dynamic value that is reached through a field, a static variable, or a call (bead haxe_ruby-jlqg.52).
class Loose {
	public static var shared:Dynamic = [1, 2];
	public static var made = 0;

	public var d:Dynamic = [1, 2];
	public var rows:Array<Dynamic> = [[1, 2]];

	public function new() {}

	public function own(index:Int):Void {
		d[index] = 5;
	}

	public static function pass(loose:Loose):Loose {
		made++;
		return loose;
	}
}

class Main {
	static function t(name:String, f:Void->Dynamic) {
		try {
			Sys.println(name + " = " + Std.string(f()));
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e) + " string=" + Std.isOfType(e, String));
		}
	}

	static function ret(n:Int):Int {
		return n;
	}

	static function afterExit(a:Array<Int>, i:Int):String {
		if (i < 0) {
			return "early";
		}
		return a[i] + "," + a[i + 1];
	}

	static function insideCheck(a:Array<Int>, i:Int):Null<Int> {
		return if (i > -1) a[i] else -7;
	}

	static function changedAfterCheck(a:Array<Int>, i:Int):Null<Int> {
		if (i >= 0) {
			i -= 2;
			return a[i];
		}
		return -7;
	}

	static function shortCircuit(a:Array<Int>, i:Int):Bool {
		return 0 <= i && a[i] == 2;
	}

	static function countDown(a:Array<Int>, start:Int):String {
		var out = "";
		var i = start;
		while (i >= 0) {
			out += a[i];
			i--;
		}
		return out + "/" + a[i];
	}

	static function skipNegative(a:Array<Int>, picks:Array<Int>):String {
		var out = "";
		for (pick in picks) {
			if (pick < 0) {
				continue;
			}
			out += a[pick];
			a[pick] = 0;
		}
		return out;
	}

	static function checkedWrite(a:Array<Int>, i:Int):String {
		if (!(i >= 0)) {
			a[i] = 5;
		} else {
			a[i] = 6;
		}
		return a.join(",");
	}

	static function checks() {
		var a = [1, 2, 3];
		t("afterExit -1", () -> afterExit(a, -1));
		t("afterExit 1", () -> afterExit(a, 1));
		t("afterExit 2", () -> afterExit(a, 2));
		t("insideCheck -1", () -> insideCheck(a, -1));
		t("insideCheck 2", () -> insideCheck(a, 2));
		t("changedAfterCheck 1", () -> changedAfterCheck(a, 1));
		t("changedAfterCheck 2", () -> changedAfterCheck(a, 2));
		t("shortCircuit -1", () -> shortCircuit(a, -1));
		t("shortCircuit 1", () -> shortCircuit(a, 1));
		t("countDown", () -> countDown(a, 2));
		t("skipNegative", () -> skipNegative(a.copy(), [2, -1, 0, -2, 2]));
		t("checkedWrite 1", () -> checkedWrite(a.copy(), 1));
		t("checkedWrite -1", () -> checkedWrite(a.copy(), -1));
	}

	static function casts() {
		var b:Base = new Base();
		var s:Base = new Sub();
		var nb:Base = null;
		var str:Dynamic = "str";
		var half:Dynamic = 1.5;
		var one:Dynamic = 1;
		var whole:Dynamic = 2.0;
		var flag:Dynamic = true;
		t("base->sub", () -> cast(b, Sub).y);
		t("sub->sub", () -> cast(s, Sub).y);
		t("sub->base", () -> cast(s, Base) == s);
		t("base->other", () -> cast(b, Other));
		t("str->base", () -> cast(str, Base));
		t("str->int", () -> cast(str, Int));
		t("float->int", () -> cast(half, Int));
		t("whole float->int", () -> cast(whole, Int) == 2);
		t("int->float", () -> cast(one, Float) + 0.5);
		t("int->int", () -> cast(one, Int));
		t("str->float", () -> cast(str, Float));
		t("str->string", () -> cast(str, String));
		t("int->string", () -> cast(one, String));
		t("int->bool", () -> cast(one, Bool));
		t("bool->bool", () -> cast(flag, Bool));
		t("null->sub", () -> cast(nb, Sub));
		t("null->int", () -> cast(null, Int));
		t("null->string", () -> cast(null, String));
		t("null->enum", () -> cast(null, Color));
		t("sub->named", () -> cast(s, Named).name());
		t("base->named", () -> cast(b, Named).name());
		t("str->named", () -> cast(str, Named));
		var color:Dynamic = Rgb(1);
		var red:Dynamic = Red;
		t("enum ok", () -> cast(color, Color));
		t("enum constant ok", () -> cast(red, Color));
		t("enum other", () -> cast(color, Shape));
		t("str->enum", () -> cast(str, Color));
		t("enum->class", () -> cast(color, Base));
		var list:Dynamic = [1, 2];
		t("array->array", () -> cast(list, Array<Dynamic>));
		t("str->array", () -> cast(str, Array<Dynamic>));
		t("unchecked", () -> {
			var unchecked:Int = cast str;
			unchecked;
		});
		t("cast in expression", () -> cast(one, Int) + cast(one, Int));
		t("cast evaluates once", () -> {
			var calls = 0;
			function next():Dynamic {
				calls++;
				return "x";
			}
			cast(next(), String) + calls;
		});
	}

	static function reads() {
		var a = [1, 2, 3];
		var i = -1;
		var empty:Array<Int> = [];
		t("a[i]", () -> a[i]);
		t("a[-2]", () -> a[-2]);
		t("a[0]", () -> a[0]);
		t("a[2]", () -> a[2]);
		t("a[len]", () -> a[a.length]);
		t("a[len-1]", () -> a[a.length - 1]);
		t("a[len-4]", () -> a[a.length - 4]);
		t("empty[len-1]", () -> empty[empty.length - 1]);
		t("a[ret(-1)]", () -> a[ret(-1)]);
		t("a[ret(1)]", () -> a[ret(1)]);
		t("a[i+1]", () -> a[i + 1]);
		t("a[i-1]", () -> a[i - 1]);
		t("a[-3]", () -> a[-3]);
		t("a[-4]", () -> a[-4]);
		t("literal[i]", () -> ["x"][i]);
		var sum = 0;
		for (k in 0...a.length) {
			sum += a[k];
		}
		var down = a.length - 1;
		while (down >= 0) {
			sum += a[down] * 10;
			down--;
		}
		var up = 0;
		while (up < a.length) {
			sum += a[up] * 100;
			up += 2;
		}
		Sys.println("sum = " + sum);
		var da:Array<Dynamic> = [1, "x"];
		t("da[i]", () -> da[i]);
		t("da[1]", () -> da[1]);
		t("da[2]", () -> da[2]);
		var dd:Dynamic = [1, 2];
		t("dd[i]", () -> dd[i]);
		t("dd[1]", () -> dd[1]);
		var fa = [1.5];
		var sa = ["x"];
		var ba = [true];
		var na = [[1], [2]];
		t("fa[i]", () -> fa[i]);
		t("sa[i]", () -> sa[i]);
		t("ba[i]", () -> ba[i]);
		t("na[1][i]", () -> na[1][i]);
		t("na[i]", () -> na[i]);
		var v = new haxe.ds.Vector<Int>(2);
		v[0] = 7;
		t("vector[i]", () -> v[i]);
		t("vector[0]", () -> v[0]);
		var stack = new Stack();
		t("stack empty last", () -> stack.last());
		t("stack atTop", () -> stack.atTop());
		stack.push("p");
		stack.push("q");
		t("stack last", () -> stack.last());
		t("stack at -1", () -> stack.at(-1));
		t("stack at 1", () -> stack.at(1));
		t("stack at 2", () -> stack.at(2));
		t("stack atTop", () -> stack.atTop());
	}

	static function writes() {
		var a = [1, 2, 3];
		var i = -1;
		t("a[-1]=9", () -> {
			a[-1] = 9;
			a;
		});
		t("a[i]=9", () -> {
			a[i] = 9;
			a;
		});
		t("a[i]+=9", () -> {
			a[i] += 9;
			a;
		});
		t("a[i]++", () -> {
			a[i]++;
			a;
		});
		t("++a[i]", () -> {
			++a[i];
			a;
		});
		t("a[ret(-2)]=9", () -> {
			a[ret(-2)] = 9;
			a;
		});
		t("a[ret(0)]=9", () -> {
			a[ret(0)] = 9;
			a;
		});
		t("a[ret(1)]+=9", () -> {
			a[ret(1)] += 9;
			a;
		});
		t("a[ret(2)]++", () -> a[ret(2)]++);
		t("a[5]=9", () -> {
			a[5] = 9;
			a;
		});
		t("value of write", () -> (a[ret(0)] = 4) + a[0]);
		var da:Array<Dynamic> = [1, "x"];
		t("da[i]=1", () -> {
			da[i] = 1;
			da;
		});
		var dd:Dynamic = [1, 2];
		t("dd[i]=3", () -> {
			dd[i] = 3;
			dd;
		});
		t("dd[0]=3", () -> {
			dd[0] = 3;
			dd;
		});
		var stack = new Stack();
		stack.push("p");
		t("stack put -1", () -> {
			stack.put(-1, "z");
			stack.all();
		});
		t("stack put 1", () -> {
			stack.put(1, "z");
			stack.all();
		});
		dynamicFieldWrites();
	}

	static function dynamicFieldWrites() {
		var loose = new Loose();
		var i = -1;
		t("field d[-1]=9", () -> {
			loose.d[-1] = 9;
			loose.d;
		});
		t("field d[i]=9", () -> {
			loose.d[i] = 9;
			loose.d;
		});
		t("field d[i]+=9", () -> {
			loose.d[i] += 9;
			loose.d;
		});
		t("field d[i]++", () -> {
			loose.d[i]++;
			loose.d;
		});
		t("field ++d[i]", () -> {
			++loose.d[i];
			loose.d;
		});
		t("field value of write", () -> (loose.d[i] = 4));
		t("this d[i]=5", () -> {
			loose.own(i);
			loose.d;
		});
		t("static d[i]=9", () -> {
			Loose.shared[i] = 9;
			Loose.shared;
		});
		t("element d[i]=9", () -> {
			loose.rows[0][i] = 9;
			loose.rows;
		});
		t("call d[ret(-1)]=9", () -> {
			Loose.pass(loose).d[ret(-1)] = 9;
			loose.d;
		});
		t("call d[ret(-1)]+=9", () -> {
			Loose.pass(loose).d[ret(-1)] += 9;
			loose.d;
		});
		t("call d[ret(-1)]++", () -> {
			Loose.pass(loose).d[ret(-1)]++;
			loose.d;
		});
		t("call d[ret(1)]=7", () -> {
			Loose.pass(loose).d[ret(1)] = 7;
			loose.d;
		});
		t("call d[ret(0)]+=7", () -> {
			Loose.pass(loose).d[ret(0)] += 7;
			loose.d;
		});
		t("call d[ret(0)]++", () -> Loose.pass(loose).d[ret(0)]++);
		t("field d[0]=3", () -> {
			loose.d[0] = 3;
			loose.d;
		});
		var anon:Dynamic = {inner: [1, 2]};
		t("anon inner[i]=4", () -> {
			anon.inner[i] = 4;
			anon.inner;
		});
		t("calls made", () -> Loose.made);
	}

	static function main() {
		casts();
		reads();
		checks();
		writes();
	}
}

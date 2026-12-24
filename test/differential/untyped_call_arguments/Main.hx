// Checks the number of arguments of a call through a value without a static function type
// (haxe_ruby-jlqg.34). Haxe passes null for each argument that the call leaves out; a Ruby lambda or
// method with a required parameter raises. A call with too many arguments is an error in both. The
// rule is one for a lambda, a method, a static function, a constructor, a stored function, and
// `Reflect.callMethod`.
//
// Each case runs in a helper that catches an exception, so one failure does not hide the next case.
enum Shape {
	Dot;
	Box(width:Null<Int>, height:Null<Int>);
}

class Counter {
	public var stored:Dynamic;
	public var typed:(Null<Int>, Null<Int>) -> String;

	public function new(start:Null<Int>, step:Null<Int>) {
		stored = (a:Dynamic, b:Dynamic) -> 'stored $a $b';
		typed = (a, b) -> 'typed $a $b $start $step';
	}

	public function add(a:Null<Int>, b:Null<Int>):String
		return 'add $a $b';

	public function optional(a:Null<Int>, ?b:Null<Int>):String
		return 'optional $a $b';

	public function standard(a:Null<Int>, b:Int = 7):String
		return 'standard $a $b';

	public dynamic function replaceable(a:Null<Int>, b:Null<Int>):String
		return 'replaceable $a $b';

	public function fails(a:Null<Int>):String
		throw "inside " + a;

	public static function shared(a:Null<Int>, b:Null<Int>):String
		return 'shared $a $b';
}

class Main {
	static function t(label:String, f:() -> Dynamic) {
		try {
			Sys.println(label + ": " + Std.string(f()));
		} catch (e:Dynamic) {
			Sys.println(label + ": " + (Std.string(e) == "inside null" ? e : "EXC"));
		}
	}

	static function log(value:Int):Int {
		Sys.println("argument " + value);
		return value;
	}

	static function describe(shape:Shape):String
		return switch (shape) {
			case Dot: "dot";
			case Box(width, height): (width == null) + " " + (height == null);
		}

	/** A `Dynamic` parameter: the author wrote no type for the function. **/
	static function callOne(callback:Dynamic):Dynamic
		return callback(1);

	static function lambdas() {
		var plain:Dynamic = (a:Null<Int>, b:Null<Int>) -> 'plain $a $b';
		t("lambda few", () -> plain(1));
		t("lambda none", () -> plain());
		t("lambda exact", () -> plain(1, 2));
		t("lambda many", () -> plain(1, 2, 3));
		t("parameter", () -> callOne(plain));
		var list:Array<Dynamic> = [plain];
		t("element", () -> list[0](1));
		var curried:Dynamic = (a:Int) -> (b:Null<Int>, c:Null<Int>) -> 'curried $a $b $c';
		t("curried", () -> curried(1)(2));
		var sum:Dynamic = null;
		sum = (n:Int, total:Null<Int>) -> n == 0 ? total : sum(n - 1, (total ?? 0) + n);
		t("recursion", () -> sum(4));
		var values:Dynamic = Reflect.makeVarArgs(args -> args.length);
		t("var args", () -> [values(), values(1, 2)]);
		var loop:Dynamic = [for (i in 0...3)(a:Null<Int>, b:Null<Int>) -> '$i $a $b'];
		t("in a loop", () -> [for (i in 0...3) loop[i](i)]);
	}

	static function members() {
		var structure:Dynamic = {
			run: (a:Null<Int>, b:Null<Int>) -> 'run $a $b',
			optional: (a:Null<Int>, ?b:Null<Int>) -> 'optional $a $b',
			standard: (a:Null<Int>, b = 4) -> 'standard $a $b'
		};
		t("structure few", () -> structure.run(1));
		t("structure many", () -> structure.run(1, 2, 3));
		t("structure optional", () -> [structure.optional(1), structure.optional()]);
		t("structure default", () -> [structure.standard(1), structure.standard()]);
		t("structure missing", () -> structure.absent(log(1)));

		var counter:Dynamic = new Counter(1, 2);
		t("method few", () -> counter.add(1));
		t("method none", () -> counter.add());
		t("method many", () -> counter.add(1, 2, 3));
		t("method optional", () -> [counter.optional(1), counter.optional()]);
		t("method default", () -> [counter.standard(1), counter.standard()]);
		t("dynamic method", () -> counter.replaceable(1));
		t("stored", () -> counter.stored(1));
		t("stored typed", () -> counter.typed(1));
		t("thrown", () -> counter.fails());
		var bound:Dynamic = counter.add;
		t("bound method", () -> bound(1));
		var owner:Dynamic = Counter;
		t("static member", () -> owner.shared(1));
		var shared:Dynamic = Counter.shared;
		t("static value", () -> shared(1));
		var make:Dynamic = Counter.new;
		t("constructor", () -> make(5).typed(1));
		var box:Dynamic = Box;
		t("enum constructor", () -> describe(box(1, null)));
	}

	/** Haxe finds the function first, and then evaluates the arguments. **/
	static function order() {
		var structure:Dynamic = {};
		structure.run = (a:Null<Int>, b:Null<Int>) -> 'first $a $b';
		t("order", () -> structure.run({
			structure.run = (a:Null<Int>, b:Null<Int>) -> 'second $a $b';
			log(3);
		}));
		var none:Dynamic = null;
		t("null function", () -> none(log(4)));
		var number:Dynamic = 3;
		t("no function", () -> number(1));
	}

	static function reflection() {
		var counter = new Counter(1, 2);
		t("reflect few", () -> Reflect.callMethod(counter, Reflect.field(counter, "add"), [1]));
		t("reflect none", () -> Reflect.callMethod(counter, Reflect.field(counter, "add"), []));
		t("reflect exact", () -> Reflect.callMethod(counter, Reflect.field(counter, "add"), [1, 2]));
		t("reflect many", () -> Reflect.callMethod(counter, Reflect.field(counter, "add"), [1, 2, 3]));
		t("reflect static", () -> Reflect.callMethod(Counter, Reflect.field(Counter, "shared"), [1]));
		var plain = (a:Null<Int>, b:Null<Int>) -> 'plain $a $b';
		t("reflect lambda", () -> Reflect.callMethod(null, plain, [1]));
	}

	/** A String or an Array member needs its arguments: null is no text and no position. **/
	static function coreMembers() {
		var list:Dynamic = [1, 2, 3];
		var text:Dynamic = "abc";
		t("join", () -> list.join());
		t("slice", () -> list.slice(1));
		t("charAt", () -> text.charAt());
		t("substr", () -> text.substr(1));
		list.length = 1;
		t("shorter", () -> list);
		var single:Dynamic = [1];
		single.length = 3;
		t("longer", () -> single);
		list.push(2);
		list.length--;
		t("one less", () -> list);
		Reflect.setField(list, "length", 0);
		t("empty", () -> list);
		t("no field", () -> [
			Reflect.hasField(list, "size"),
			Reflect.hasField(text, "size"),
			Reflect.hasField(5, "size")
		]);
	}

	static function main() {
		lambdas();
		members();
		order();
		reflection();
		coreMembers();
	}
}

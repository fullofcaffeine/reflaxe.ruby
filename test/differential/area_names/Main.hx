// Area fixture: Haxe names that are Ruby keywords or common Ruby method names, used as locals, statics, parameters, and enum constructors. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. Pairs of members that get one Ruby name (nil and nil_,
// nextVal and next_val, fooBar and foo_bar, getX and get_x) were declared here and never read; they are now compile errors
// (scripts/ci/ruby-name-collision-diagnostics.js) and are removed. From the 2026-11-29 compiler review.
class K {
	public var end:Int = 1;
	public var then:Int = 2;
	public var begin:Int = 3;
	public var self:Int = 4;
	public var nil:Int = 5;
	public var def:Int = 6;
	public var hash:Int = 7;
	public var send:Int = 8;
	public var method:Int = 9;
	public var display:Int = 10;
	public var freeze:Int = 11;
	public var object_id:Int = 12;
	public var puts:Int = 13;
	public var loop:Int = 14;
	public var rescue:Int = 15;
	public var ensure:Int = 16;
	public var unless:Int = 17;
	public var until:Int = 18;
	public var yield:Int = 19;
	public var module:Int = 20;
	public var alias:Int = 21;
	public var undef:Int = 22;
	public var redo:Int = 23;
	public var retry:Int = 24;
	public var elsif:Int = 25;
	public var not:Int = 26;
	public var and:Int = 27;
	public var or:Int = 28;
	public var when:Int = 29;
	public var initialize:Int = 30;
	public var inspect:Int = 31;
	public var to_s:Int = 32;
	public var dup:Int = 34;
	public var tap:Int = 35;
	public var instance_variable_get:Int = 36;
	public var respond_to:Int = 37;
	public var equal:Int = 38;
	public var name:Int = 39;
	public var id:Int = 40;
	public var type:Int = 41;
	public var call:Int = 42;
	public var lambda:Int = 43;
	public var proc:Int = 44;
	public var raise:Int = 45;
	public var require:Int = 46;
	public var print:Int = 47;
	public var p:Int = 48;
	public var format:Int = 49;
	public var test:Int = 50;
	public var is_a:Int = 51;

	public function new() {}
}

class M {
	public function new() {}

	public function end():String
		return "end";

	public function then():String
		return "then";

	public function begin():String
		return "begin";

	public function self():String
		return "self";

	public function nil():String
		return "nil";

	public function puts(s:String):String
		return "puts" + s;

	public function send(a:Int):String
		return "send" + a;

	public function method(a:Int):String
		return "method" + a;

	public function hash():String
		return "hash";

	public function display():String
		return "display";

	public function freeze():String
		return "freeze";

	public function loop():String
		return "loop";

	public function def():String
		return "def";

	public function rescue():String
		return "rescue";

	public function yield():String
		return "yield";

	public function module():String
		return "module";

	public function unless():String
		return "unless";

	public function initialize():String
		return "initialize";

	public function inspect():String
		return "inspect";

	public function to_s():String
		return "to_s";

	public function raise():String
		return "raise";

	public function require(s:String):String
		return "require" + s;

	public function print():String
		return "print";

	public function p():String
		return "p";

	public function call():String
		return "call";

	public function object_id():String
		return "oid";

	public function dup():String
		return "dup";

	public function tap():String
		return "tap";

	public function instance_of():String
		return "io";

	public function is_a(x:Int):String
		return "is_a" + x;

	public function respond_to(x:Int):String
		return "rt" + x;

	public function equal(x:Int):String
		return "eq" + x;

	public function name():String
		return "name";

	public function test():String
		return "test";

	public function format():String
		return "format";

	public function lambda():String
		return "lambda";

	public function proc():String
		return "proc";

	public function not():String
		return "not";

	public function and():String
		return "and";

	public function or():String
		return "or";

	public function when():String
		return "when";

	public function alias():String
		return "alias";

	public function undef():String
		return "undef";

	public function retry():String
		return "retry";

	public function redo():String
		return "redo";

	public function ensure():String
		return "ensure";

	public function elsif():String
		return "elsif";

	public function until():String
		return "until";

	public function defined():String
		return "defined";

	public function __method__():String
		return "mm";

	public function binding():String
		return "binding";

	public function exit():String
		return "exit";

	public function sleep():String
		return "sleep";

	public function fail():String
		return "fail";

	public function gets():String
		return "gets";

	public function rand():String
		return "rand";

	public function catch_():String
		return "catch";

	public function singleton_class():String
		return "sc";

	public function extend():String
		return "extend";

	public function instance_variables():String
		return "iv";

	public function methods():String
		return "methods";

	public function public_send():String
		return "ps";

	public function instance_eval():String
		return "ie";

	public function to_string_():String
		return "ts";

	public function nextVal():String
		return "nv";
}

class MS {
	public static function new_():String
		return "new_";

	public static function allocate():String
		return "allocate";

	public static function superclass():String
		return "superclass";

	public static function name():String
		return "sname";

	public static function instance_methods():String
		return "im";

	public static function ancestors():String
		return "anc";

	public static function include():String
		return "include";

	public static function attr_accessor():String
		return "aa";

	public static function private_():String
		return "priv";

	public static function define_method():String
		return "dm";

	public static function to_s():String
		return "sto_s";

	public static function hash():String
		return "shash";

	public static function freeze():String
		return "sfreeze";

	public static function instance_method():String
		return "sim";

	public static function const_get():String
		return "cg";

	public static function class_eval():String
		return "ce";

	public static function method(i:Int):String
		return "smethod" + i;

	public static function send(i:Int):String
		return "ssend" + i;
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e));
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function kw(end:Int, then:Int, begin:Int, self:Int, nil:Int, def:Int, rescue:Int, ensure:Int, unless:Int, until:Int, yield:Int, module:Int,
			alias:Int, undef:Int, redo:Int, retry:Int, elsif:Int, not:Int, and:Int, or:Int, when:Int, __FILE__:Int, __LINE__:Int, BEGIN:Int, END:Int,
			defined:Int):Int
		return end + then + begin + self + nil + def + rescue + ensure + unless + until + yield + module + alias + undef + redo + retry + elsif + not + and
			+ or + when + __FILE__ + __LINE__ + BEGIN + END + defined;

	static function main() {
		t("statics", () -> {
			p([
				MS.new_(),
				MS.allocate(),
				MS.superclass(),
				MS.name(),
				MS.instance_methods(),
				MS.ancestors(),
				MS.include(),
				MS.attr_accessor(),
				MS.private_(),
				MS.define_method(),
				MS.to_s(),
				MS.hash(),
				MS.freeze(),
				MS.instance_method(),
				MS.const_get(),
				MS.class_eval(),
				MS.method(1),
				MS.send(2)
			].join(","));
			var m = new M();
			p(m.end());
			p(Type.getClassName(M));
			p(Std.isOfType(m, M));
		});
		t("kwparams", () -> {
			p(kw(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26));
		});
		t("locals", () -> {
			var end = 1;
			var then = 2;
			var begin = 3;
			var self = 4;
			var nil = 5;
			var def = 6;
			var puts = 7;
			var loop = 8;
			var rescue = 9;
			var ensure = 10;
			var unless = 11;
			var until = 12;
			var yield = 13;
			var module = 14;
			var alias = 15;
			var redo = 16;
			var retry = 17;
			var not = 18;
			var and = 19;
			var or = 20;
			var when = 21;
			var elsif = 22;
			var undef = 23;
			var lambda = 24;
			var proc = 25;
			var raise = 26;
			var require = 27;
			var p2 = 28;
			var print = 29;
			var __method__ = 30;
			var defined = 31;
			var binding = 32;
			var block_given = 33;
			var format = 34;
			var sleep = 35;
			var gets = 36;
			var rand = 37;
			var exit = 38;
			var fail = 39;
			var srand = 40;
			var caller = 41;
			var abort = 42;
			var at_exit = 43;
			p(end + then + begin + self + nil + def + puts + loop + rescue + ensure + unless + until + yield + module + alias + redo + retry + not + and
				+ or + when + elsif + undef + lambda + proc + raise + require + p2 + print + __method__ + defined + binding + block_given + format + sleep
				+ gets + rand + exit + fail + srand + caller + abort + at_exit);
			var f = () -> end + self + nil;
			p(f());
		});
		t("upper", () -> {
			var X = 1;
			var Foo = 2;
			var MAX_VALUE = 3;
			X = 10;
			Foo += 1;
			MAX_VALUE++;
			p(X + Foo + MAX_VALUE);
			var String2 = "s";
			p(String2);
			var Main2 = 5;
			p(Main2);
			var f = () -> {
				X++;
				return X;
			};
			p(f());
			p(X);
			for (I in 0...2)
				p(I);
			var Arr = [1];
			Arr.push(2);
			p(Arr);
			function Fn(A:Int, B:Int)
				return A - B;
			p(Fn(5, 3));
			var Kernel = 3;
			var Object = 4;
			var Hash = 5;
			var Integer = 6;
			p(Kernel + Object + Hash + Integer);
			p(Std.string([1].length));
			var m = new Map<String, Int>();
			m["a"] = Hash;
			p(m["a"]);
		});
		t("temps", () -> {
			var __hx0 = 1;
			var _g = 2;
			var _g1 = 3;
			var tmp = 4;
			var tmp1 = 5;
			var haxe_exception = 6;
			var haxe_thrown = 7;
			var index = 8;
			var fh = 9;
			var v = 10;
			var e = 11;
			var g = 12;
			var hx_iter = 13;
			var arr = [10, 20];
			var s = 0;
			for (x in arr)
				s += x;
			var k = 0;
			arr[k++] += 1;
			var m = ["a" => 1];
			m["a"] += 1;
			m["a"]++;
			try {
				throw "x";
			} catch (err:String) {
				s += 1;
			}
			var o = new K();
			getK(o).end += 1;
			var q = switch (Std.int(s / 100)) {
				case 0: tmp;
				default: _g;
			};
			p(__hx0 + _g + _g1 + tmp + tmp1 + haxe_exception + haxe_thrown + index + fh + v + e + g + hx_iter + s + q + k + arr[0]);
		});
		t("shadow", () -> {
			var x = 1;
			{
				var x = 2;
				p(x);
				{
					var x = x + 10;
					p(x);
				}
				p(x);
			}
			p(x);
			var f = function(x:Int) {
				var y = x;
				var x = y * 2;
				return x;
			};
			p(f(5));
			p(x);
			for (x in 0...1) {
				p(x);
			}
			p(x);
			var a = [for (x in [7]) x];
			p(x);
			if (true) {
				var x = "str";
				p(x);
			}
			p(x);
			switch (3) {
				case x: p(x);
			}
			p(x);
			try {
				throw 9;
			} catch (x:Int) {
				p(x);
			}
			p(x);
		});
		t("shadow2", () -> {
			var p2 = 1;
			var g = () -> {
				var p2 = 2;
				return p2;
			};
			p(g());
			p(p2);
			var h = (p2:Int) -> p2 + 1;
			p(h(10));
			p(p2);
			var i = 5;
			var fs = [for (i in 0...2)() -> i];
			p(fs[1]());
			p(i);
		});
		t("shadow3", () -> {
			var name = "outer";
			var o = new N("inner");
			p(o.get(name));
			p(o.shadow("arg"));
			p(N.sname());
		});
		t("enumnames", () -> {
			p(Q.Nil);
			p(Q.Self(1));
			p(Q.End);
			p(Q.Class);
			p(switch (Q.Self(4)) {
				case Self(self): self;
				default: 0;
			});
			p(Type.enumIndex(Q.Class));
			p(Q.String);
			p(Q.Object == Q.Object);
		});
	}

	static function getK(k:K):K
		return k;
}

enum Q {
	Nil;
	Self(self:Int);
	End;
	Class;
	String;
	Object;
}

class N {
	var name:String;

	public function new(name:String)
		this.name = name;

	public function get(n:String):String
		return name + "/" + n;

	public function shadow(name:String):String
		return this.name + "/" + name;

	public static function sname():String {
		var name = "local";
		return name;
	}
}

class CC {
	public var fooBar = 1;
	public var URLPath = 5;

	public function new() {}

	public function getX()
		return 3;
}

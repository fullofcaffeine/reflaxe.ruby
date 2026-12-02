// Cases from the names area that match the interpreter: fields and methods whose names are
// Ruby keywords or Ruby Object and Class methods (initialize, send, hash, new_, name, ...),
// locals that differ only in case or underscore (fooBar, foo_bar), and structure fields named
// length, size, or keys. Each case runs in a helper that catches an exception, so one failure
// does not hide the next case. The case that does not match is in area_names_gaps. Two members
// that get one Ruby name are a compile error (scripts/ci/ruby-name-collision-diagnostics.js).
// From the 2026-11-29 compiler review.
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
		t("fields", () -> {
			var k = new K();
			p(k.end + k.then + k.begin + k.self + k.nil + k.def + k.hash + k.send + k.method + k.display + k.freeze + k.object_id + k.puts + k.loop
				+ k.rescue + k.ensure + k.unless + k.until + k.yield + k.module + k.alias + k.undef + k.redo + k.retry + k.elsif + k.not + k.and + k.or
				+ k.when + k.initialize + k.inspect + k.to_s + 33 + k.dup + k.tap + k.instance_variable_get + k.respond_to + k.equal + k.name + k.id + k.type
				+ k.call + k.lambda + k.proc + k.raise + k.require + k.print + k.p + k.format + k.test + k.is_a);
			k.end = 100;
			k.self += 1;
			k.hash++;
			p(k.end + k.self + k.hash);
			p(Std.string(k).length > 0);
			var m = new Map<K, Int>();
			m[k] = 1;
			p(m[k]);
		});
		t("methods", () -> {
			var m = new M();
			p([
				m.end(),
				m.then(),
				m.begin(),
				m.self(),
				m.nil(),
				m.puts("x"),
				m.send(1),
				m.method(2),
				m.hash(),
				m.display(),
				m.freeze(),
				m.loop(),
				m.def(),
				m.rescue(),
				m.yield(),
				m.module(),
				m.unless(),
				m.initialize(),
				m.inspect(),
				m.to_s(),
				m.raise(),
				m.require("r"),
				m.print(),
				m.p(),
				m.call(),
				m.object_id(),
				m.dup(),
				m.tap(),
				m.instance_of(),
				m.is_a(1),
				m.respond_to(2),
				m.equal(3),
				m.name(),
				m.test(),
				m.format(),
				m.lambda(),
				m.proc(),
				m.not(),
				m.and(),
				m.or(),
				m.when(),
				m.alias(),
				m.undef(),
				m.retry(),
				m.redo(),
				m.ensure(),
				m.elsif(),
				m.until(),
				m.defined(),
				m.__method__(),
				m.binding(),
				m.exit(),
				m.sleep(),
				m.fail(),
				m.gets(),
				m.rand(),
				m.catch_(),
				m.singleton_class(),
				m.extend(),
				m.instance_variables(),
				m.methods(),
				m.public_send(),
				m.instance_eval(),
				m.to_string_(),
				m.nextVal()
			].join(","));
		});
		t("methods-after", () -> {
			var m = new M();
			p(Std.string(m).length > 0);
			var mp = new Map<M, Int>();
			mp[m] = 1;
			p(mp.exists(m));
			p([m].indexOf(m));
			p(m == m);
			var d:Dynamic = m;
			p(d.end());
			p(Reflect.callMethod(m, Reflect.field(m, "hash"), []));
			p(Type.getClassName(Type.getClass(m)));
			var f = m.send;
			p(f(5));
		});
		t("case", () -> {
			var fooBar = 1;
			var foo_bar = 2;
			var FooBar = 3;
			var fooBAR = 4;
			var foobar = 5;
			p(fooBar + foo_bar * 10 + FooBar * 100 + fooBAR * 1000 + foobar * 10000);
			var o = new CC();
			p(o.fooBar + o.getX() * 100 + o.URLPath * 10000);
		});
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
			p(Type.getClassName(MS));
			var f = MS.send;
			p(f(3));
			p(Reflect.callMethod(MS, Reflect.field(MS, "name"), []));
			p(N.sname() + new N("n").get("x") + new N("n").shadow("y"));
		});
		t("anonkw", () -> {
			var o = {
				end: 1,
				self: 2,
				"class": 3,
				nil: 4,
				hash: 5,
				length: 6,
				size: 7,
				keys: 8
			};
			p(o.end + o.self + o.nil + o.hash + o.length + o.size + o.keys + Reflect.field(o, "class"));
			var d:Dynamic = o;
			p(d.end + d.hash + d.keys);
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

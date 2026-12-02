// Checks renamed members through a class hierarchy: a member with a Ruby Object method name
// (hash, send, method, freeze) that an interface declares, a parent defines, and a child
// overrides and calls through super; static members named like Ruby Class methods (name) or that
// differ only in a leading underscore (_count, count); a backing field next to its property;
// an abstract; and the same members through Dynamic and Reflect. From the 2026-11-29 compiler
// review (haxe_ruby-jlqg.9).
interface Hashy {
	function hash():Int;
	function _m():String;
}

class Base implements Hashy {
	public var freeze:Int = 1;

	public static var name:String = "static name";
	public static var _count:Int = 0;
	public static var count:Int = 5;

	public function new() {}

	public function hash():Int
		return 1;

	public function _m():String
		return "base _m";

	public dynamic function send(x:Int):Int
		return x + 1;

	public var dup(get, never):Int;

	function get_dup():Int
		return 42;

	public var _backing:Int = 3;
	public var backing(get, set):Int;

	function get_backing()
		return _backing;

	function set_backing(v)
		return _backing = v;
}

class Child extends Base {
	override public function hash():Int
		return super.hash() + 10;

	override public function _m():String
		return "child " + super._m();

	public function method(a:Int):Int
		return a * 2;
}

abstract Meters(Int) {
	public function new(v:Int)
		this = v;

	public function inspect():String
		return this + "m";

	public static function name():String
		return "meters";
}

class Main {
	static function main() {
		var c = new Child();
		var b:Base = c;
		var h:Hashy = c;
		Sys.println(c.hash() + b.hash() + h.hash());
		Sys.println(h._m() + "/" + c._m());
		Sys.println(c.send(1));
		c.send = (x) -> x * 100;
		Sys.println(c.send(1));
		var f = b.send;
		Sys.println(f(2));
		Sys.println(c.dup + c.freeze + c.method(4));
		c.backing = 9;
		Sys.println(c.backing + c._backing);
		Sys.println(Base.name + Base._count + Base.count);
		Base._count++;
		Base.name = "renamed";
		Sys.println(Base.name + Base._count + Base.count);
		var d:Dynamic = c;
		Sys.println(d.hash() + d.method(3) + d.freeze);
		Sys.println(Reflect.getProperty(c, "backing") + Reflect.field(c, "freeze"));
		Reflect.setProperty(c, "backing", 11);
		Reflect.setField(c, "freeze", 2);
		Sys.println(c.backing + c.freeze);
		Sys.println(Reflect.field(Base, "name") + "/" + Reflect.field(Base, "_count"));
		var m = new Meters(3);
		Sys.println(m.inspect() + Meters.name());
		var mp = new Map<Base, Int>();
		mp[c] = 1;
		Sys.println(mp[c]);
		Sys.println(Type.getInstanceFields(Child).indexOf("method") != -1);
		Sys.println(Type.getClassName(Type.getClass(c)));
	}
}

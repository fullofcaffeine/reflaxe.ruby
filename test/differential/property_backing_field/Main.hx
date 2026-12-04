// Properties next to the field that stores their value. A property that has accessors and no
// storage (`var v(get, set)`) has no Ruby member of its own, so the backing field `_v` must not
// take the Ruby name `v`: Reflect would then read the field as the property and call the
// property's getter for the field. Also checks @:isVar, each access pair, static properties,
// inheritance, an interface, and Reflect.fields of a String and an Array.
// Bead haxe_ruby-jlqg.59.
// getter/setter with a separate backing field
class Backed {
	var _v:Int = 1;

	public var v(get, set):Int;

	public function new() {}

	function get_v():Int {
		Sys.println("get_v");
		return _v + 100;
	}

	function set_v(x:Int):Int {
		Sys.println("set_v " + x);
		return _v = x * 2;
	}
}

// @:isVar property: the storage has the name of the property
class IsVar {
	@:isVar public var v(get, set):Int = 5;

	public function new() {}

	function get_v():Int {
		Sys.println("isvar get");
		return v + 100;
	}

	function set_v(x:Int):Int {
		Sys.println("isvar set " + x);
		return v = x + 1;
	}

	public function raw():Int
		return @:bypassAccessor v;
}

// a backing field and an @:isVar property with one converted name
class Both {
	var _v:Int = 1;

	@:isVar public var v(get, set):Int = 5;

	public function new() {}

	function get_v():Int
		return v + _v;

	function set_v(x:Int):Int {
		_v = x;
		return v = x * 3;
	}
}

// default/null, default/set, get/default, get/never, null/default
class Access {
	public var ro(default, null):Int = 3;
	public var ds(default, set):Int = 4;
	public var gd(get, default):Int = 6;
	public var gn(get, never):Int;
	public var nd(null, default):Int = 8;

	public function new() {}

	function set_ds(x:Int):Int {
		Sys.println("set_ds " + x);
		return ds = x + 10;
	}

	function get_gd():Int {
		Sys.println("get_gd");
		return gd * 2;
	}

	function get_gn():Int
		return 42;

	public function bump():Int {
		ro++;
		ds += 1;
		gd = 7;
		return ro;
	}

	public function readNd():Int
		return nd;
}

// two fields whose names differ from the property only by an underscore
class Names {
	var _count:Int = 0;
	var count_:Int = 10;

	public var count(get, set):Int;

	public function new() {}

	function get_count():Int
		return _count + count_;

	function set_count(x:Int):Int {
		_count = x;
		return x;
	}
}

class Stat {
	static var _s:String = "init";
	public static var s(get, set):String;

	static function get_s():String {
		Sys.println("get_s");
		return _s + "?";
	}

	static function set_s(x:String):String {
		Sys.println("set_s " + x);
		return _s = x + "!";
	}

	@:isVar public static var t(get, set):Int = 2;

	static function get_t():Int
		return t * 10;

	static function set_t(x:Int):Int
		return t = x + 1;
}

// the child overrides an accessor
class Child extends Backed {
	override function get_v():Int {
		Sys.println("child get_v");
		return super.get_v() + 1000;
	}
}

// the parent declares the property, the child the backing field
class Parent {
	public var size(get, set):Int;

	public function new() {}

	function get_size():Int
		return 1;

	function set_size(x:Int):Int
		return x;
}

class Kid extends Parent {
	var _size:Int = 30;

	override function get_size():Int
		return _size;

	override function set_size(x:Int):Int
		return _size = x;
}

// the parent declares the backing field, the child the property
class Base2 {
	var _n:Int = 7;

	public function new() {}
}

class Kid2 extends Base2 {
	public var n(get, never):Int;

	function get_n():Int
		return _n * 2;
}

interface HasV {
	var v(get, set):Int;
}

class Impl implements HasV {
	var _v = 9;

	public var v(get, set):Int;

	public function new() {}

	function get_v():Int
		return _v;

	function set_v(x:Int):Int
		return _v = x;
}

class Main {
	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function sorted(names:Array<String>):Array<String> {
		names.sort(Reflect.compare);
		return names;
	}

	static function main() {
		var b = new Backed();
		p(b.v);
		b.v = 4;
		p(b.v);
		b.v += 3;
		p(b.v);
		p(b.v++);
		p(b.v);

		// Reflect sees the field `_v` and the property `v` as two names.
		p(Reflect.field(b, "_v"));
		p(Reflect.field(b, "v"));
		p(Reflect.hasField(b, "_v"));
		p(Reflect.hasField(b, "v"));
		p(Reflect.getProperty(b, "v"));
		p(Reflect.getProperty(b, "_v"));
		Reflect.setField(b, "_v", 9);
		p(b.v);
		Reflect.setProperty(b, "v", 4);
		p(Reflect.field(b, "_v"));
		Reflect.setProperty(b, "_v", 6);
		p(Reflect.field(b, "_v"));
		var d:Dynamic = b;
		p(d._v);
		d._v = 12;
		p(b.v);

		var i = new IsVar();
		p(i.v);
		i.v = 1;
		p(i.v);
		p(i.raw());
		i.v += 2;
		p(i.raw());
		p(Reflect.field(i, "v"));
		Reflect.setField(i, "v", 77);
		p(i.raw());
		p(Reflect.getProperty(i, "v"));

		var both = new Both();
		p(both.v);
		both.v = 2;
		p(both.v);
		p(Reflect.field(both, "v"));
		p(Reflect.field(both, "_v"));
		p(Reflect.getProperty(both, "v"));
		p(Reflect.getProperty(both, "_v"));
		Reflect.setProperty(both, "v", 10);
		p(Reflect.field(both, "v"));
		p(Reflect.field(both, "_v"));

		var a = new Access();
		p(a.ro);
		p(a.ds);
		a.ds = 1;
		p(a.ds);
		p(a.gd);
		a.gd = 20;
		p(a.gd);
		p(a.gn);
		a.nd = 80;
		p(a.readNd());
		p(a.bump());
		p(a.ds);
		p(a.gd);

		var n = new Names();
		p(n.count);
		n.count = 5;
		p(n.count);
		p(Reflect.field(n, "_count"));
		p(Reflect.field(n, "count_"));
		p(Reflect.field(n, "count"));

		p(Stat.s);
		Stat.s = "x";
		p(Stat.s);
		p(Reflect.field(Stat, "_s"));
		p(Reflect.field(Stat, "s"));
		p(Reflect.getProperty(Stat, "s"));
		p(Reflect.getProperty(Stat, "_s"));
		Reflect.setProperty(Stat, "s", "y");
		p(Reflect.field(Stat, "_s"));
		p(Stat.t);
		Stat.t = 5;
		p(Stat.t);
		Stat.t += 1;
		p(Stat.t);

		var c = new Child();
		p(c.v);
		c.v = 2;
		p(c.v);
		p(Reflect.getProperty(c, "_v"));

		var k = new Kid();
		p(k.size);
		k.size = 31;
		p(k.size);
		var asParent:Parent = k;
		p(asParent.size);
		p(Reflect.getProperty(k, "size"));
		p(Reflect.field(k, "_size"));
		p(Reflect.field(k, "size"));
		p(Reflect.getProperty(k, "_size"));

		var k2 = new Kid2();
		p(k2.n);
		p(Reflect.field(k2, "_n"));
		p(Reflect.getProperty(k2, "n"));

		var h:HasV = new Impl();
		h.v = 11;
		p(h.v);
		h.v++;
		p(h.v);
		p(Reflect.field(h, "_v"));
		p(Reflect.field(h, "v"));

		// A String or an Array has the one field `length`, not the methods of the Ruby class.
		p(sorted(Reflect.fields("s")));
		p(sorted(Reflect.fields("")));
		p(sorted(Reflect.fields([1, 2])));
	}
}

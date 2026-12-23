// Each kind of type that can have an `__init__`, and Haxe code that needs real lowering in one.
interface Shape {
	static function __init__():Void {
		Sys.println("Shape.init");
	}
}

class OnlyInit {
	static function __init__() {
		Sys.println("OnlyInit.init");
	}
}

class Unused {
	static function __init__() {
		Sys.println("Unused.init");
	}
}

// Nothing reads this class, and it has an empty `__init__`.
class Empty {
	static function __init__() {}
}

abstract Meter(Int) {
	public static var z = 4;

	static function __init__() {
		Sys.println("Meter.init " + z);
	}
}

class Base {
	public static var log = ["b"];

	static function __init__() {
		log.push("Base.init");
		Sys.println("Base.init");
	}

	public function new() {}
}

class Sub extends Base {
	public static var k = 3;

	static function __init__() {
		Base.log.push("Sub.init");
		Sys.println("Sub.init");
	}
}

private class Hidden {
	public static var seen = "no";

	static function __init__() {
		seen = "hidden " + Sub.k;
	}
}

class Code {
	static function __init__() {
		var add = function(x:Int) return x + 1;
		for (i in 0...2) {
			Sys.println("loop " + add(i));
		}
		try {
			throw "boom";
		} catch (e:String) {
			Sys.println(e);
		}
	}
}

class Kinds {
	public static function show():Void {
		Sys.println(Meter.z + " " + Base.log.join(",") + " " + Hidden.seen);
		Sys.println(new Sub() != null);
	}
}

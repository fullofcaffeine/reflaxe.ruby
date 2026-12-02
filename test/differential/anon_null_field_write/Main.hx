// Checks a field write through a null anonymous structure. Haxe throws; the Ruby write helper returned without an error, so the assignment was a silent no-op. Covers =, += and ++ on a null structure, a
// null structure inside another one, and that the same writes and Reflect.setField still work on a real structure. Reflect.setField on null is left out: Haxe does not specify it, and the runtime test owns the Ruby no-op. From haxe_ruby-jlqg.24.
typedef Point = {
	var x:Int;
	var ?label:String;
}

typedef Holder = {
	var point:Point;
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
			Sys.println(name + " no exception");
		} catch (e:Dynamic) {
			Sys.println(name + " EXC");
		}
	}

	static function make(present:Bool):Point {
		return present ? {x: 1} : null;
	}

	static function ret(n:Int):Int {
		return n;
	}

	static function main() {
		t("null-assign", () -> {
			var o = make(false);
			o.x = ret(1);
			Sys.println("after null assign");
		});
		t("null-assign-value", () -> {
			var o = make(false);
			var stored = o.x = ret(2);
			Sys.println("stored " + stored);
		});
		t("null-optional-field", () -> {
			var o = make(false);
			o.label = "a" + ret(3);
			Sys.println("after null optional assign");
		});
		t("null-compound", () -> {
			var o = make(false);
			o.x += ret(1);
			Sys.println("after null compound");
		});
		t("null-increment", () -> {
			var o = make(false);
			o.x++;
			Sys.println("after null increment");
		});
		t("null-nested", () -> {
			var h:Holder = {point: make(false)};
			h.point.x = ret(4);
			Sys.println("after null nested");
		});
		t("null-holder", () -> {
			var h:Holder = null;
			if (ret(1) == 2) {
				h = {point: make(true)};
			}
			h.point = make(true);
			Sys.println("after null holder");
		});
		t("present", () -> {
			var o = make(true);
			o.x = ret(5);
			o.label = "l" + ret(6);
			o.x += ret(1);
			o.x++;
			var h:Holder = {point: o};
			h.point.x = h.point.x + ret(10);
			Sys.println(o.x + " " + o.label + " " + h.point.x);
		});
		t("reflect-present", () -> {
			var o = make(true);
			Reflect.setField(o, "x", ret(8));
			Sys.println(o.x);
		});
	}
}

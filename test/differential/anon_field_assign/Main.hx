// Checks assignment to a field of an anonymous structure (`o.x = 5`, `o.x += 1`, `o.x++`) when
// the structure is a typed local, an optional field, a call result, a parameter, an array element, a
// class field, or a constrained type parameter. From the 2026-11-29 compiler review.
typedef Opt = {?a:Int, c:Int}
typedef Pt = {x:Int, y:Int}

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

	static function mk():Pt
		return {x: 1, y: 2};

	static function mkn():Null<Pt>
		return {x: 1, y: 2};

	static function main() {
		t("infer", () -> {
			var o = {c: 1};
			o.c = 2;
			p(o.c);
		});
		t("typedef", () -> {
			var o:Pt = {x: 1, y: 2};
			o.x = 5;
			o.y += 1;
			o.x++;
			p(o.x + o.y);
		});
		t("optional", () -> {
			var o:Opt = {c: 1};
			o.a = 5;
			p(o.a);
		});
		t("optional-c", () -> {
			var o:Opt = {c: 1};
			o.c = 5;
			p(o.c);
		});
		t("ret", () -> {
			var o = mk();
			o.x = 9;
			p(o.x);
			mk().x = 3;
		});
		t("nullret", () -> {
			var o = mkn();
			o.x = 9;
			p(o.x);
		});
		t("nulllocal", () -> {
			var o:Null<Pt> = {x: 1, y: 2};
			o.x = 9;
			p(o.x);
		});
		t("copy", () -> {
			var o = {a: 1};
			var c = Reflect.copy(o);
			c.a = 2;
			p(o.a + c.a);
		});
		t("param", () -> {
			function set(o:Pt) {
				o.x = 42;
			}
			var o:Pt = {x: 1, y: 2};
			set(o);
			p(o.x);
		});
		t("nested", () -> {
			var o = {in1: {v: 1}};
			o.in1.v = 7;
			o.in1.v += 1;
			p(o.in1.v);
		});
		t("arr", () -> {
			var a:Array<Pt> = [{x: 1, y: 2}];
			a[0].x = 8;
			a[0].y++;
			p(a[0].x + a[0].y);
			for (q in a)
				q.x = 100;
			p(a[0].x);
		});
		t("field", () -> {
			var h = new Hold();
			h.pt.x = 6;
			h.opt.a = 3;
			p(h.pt.x + h.opt.a);
		});
		t("generic", () -> {
			function setg<T:{x:Int}>(o:T) {
				o.x = 77;
			}
			var o:Pt = {x: 1, y: 2};
			setg(o);
			p(o.x);
		});
	}
}

class Hold {
	public var pt:Pt = {x: 1, y: 1};
	public var opt:Opt = {c: 0};

	public function new() {}
}

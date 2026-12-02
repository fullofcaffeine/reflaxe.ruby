// Checks a class whose methods have the names of Ruby Object methods (send, method, hash,
// inspect, object_id, ...): direct calls, Dynamic calls, Reflect, method closures, use as a Map
// key, and Type.typeof. From the 2026-11-29 compiler review.
class M {
	public function new() {}

	public function send(a:Int):String
		return "send" + a;

	public function method(a:Int):String
		return "method" + a;

	public function hash():String
		return "hash";

	public function inspect():String
		return "inspect";

	public function to_s():String
		return "to_s";

	public function object_id():String
		return "oid";

	public function is_a(x:Int):String
		return "is_a" + x;

	public function respond_to(x:Int):String
		return "rt" + x;

	public function instance_variable_get():String
		return "ivg";

	public function dup():String
		return "dup";

	public function tap():String
		return "tap";

	public function equal(x:Int):String
		return "eq" + x;

	public function methods():String
		return "ms";

	public function public_send():String
		return "ps";

	public function freeze():String
		return "fr";

	public function nil():String
		return "nil";

	public function instance_variables():String
		return "ivs";

	public function call():String
		return "call";

	public function display():String
		return "disp";

	public function extend():String
		return "ext";

	public function singleton_class():String
		return "sc";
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

	static function main() {
		var m = new M();
		t("call", () -> p([
			m.send(1),
			m.method(2),
			m.hash(),
			m.inspect(),
			m.to_s(),
			m.object_id(),
			m.is_a(1),
			m.respond_to(2),
			m.instance_variable_get(),
			m.dup(),
			m.tap(),
			m.equal(3),
			m.methods(),
			m.public_send(),
			m.freeze(),
			m.nil(),
			m.instance_variables(),
			m.call(),
			m.display(),
			m.extend(),
			m.singleton_class()
		].join(",")));
		t("str", () -> p(Std.string(m).length > 0));
		t("map", () -> {
			var mp = new Map<M, Int>();
			mp[m] = 1;
			p(mp.exists(m));
			p(mp[m]);
		});
		t("arr", () -> {
			p([m].indexOf(m));
			p(m == m);
			p([m].contains(m));
		});
		t("dyn", () -> {
			var d:Dynamic = m;
			p(d.hash());
			p(d.send(3));
		});
		t("refl", () -> {
			p(Reflect.callMethod(m, Reflect.field(m, "hash"), []));
			p(Type.getClassName(Type.getClass(m)));
			p(Std.isOfType(m, M));
			p(Reflect.hasField(m, "x"));
		});
		t("closure", () -> {
			var f = m.send;
			p(f(5));
			var g = m.method;
			p(g(6));
		});
		t("exc", () -> {
			try {
				throw m;
			} catch (e:M) {
				p("caught M");
			}
		});
		t("enumv", () -> {
			// A method named `call` must not make the object a function value.
			p(switch (Type.typeof(m)) {
				case TClass(_): "TClass";
				case TFunction: "TFunction";
				case _: "other";
			});
			p(Reflect.isFunction(m));
		});
	}
}

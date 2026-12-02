// Checks a class whose fields have the names of Ruby Object methods or keywords (hash, send,
// initialize, self, end, ...): reads, writes, use as a Map key, and Reflect. Reflect.fields must
// give the Haxe names. From the 2026-11-29 compiler review.
class K {
	public var hash:Int = 7;
	public var send:Int = 8;
	public var method:Int = 9;
	public var object_id:Int = 12;
	public var initialize:Int = 30;
	public var inspect:Int = 31;
	public var to_s:Int = 32;
	public var dup:Int = 34;
	public var instance_variable_get:Int = 36;
	public var respond_to:Int = 37;
	public var name:Int = 39;
	public var freeze:Int = 3;
	public var display:Int = 4;
	public var nil:Int = 5;
	public var self:Int = 6;
	public var end:Int = 1;
	public var puts:Int = 2;
	public var loop:Int = 2;

	public function new() {}

	public function sum()
		return hash + send + method + self + end + nil + puts + loop;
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
		var k = new K();
		t("a", () -> p(k.hash + k.send + k.method + k.object_id));
		t("b", () -> p(k.initialize));
		t("c", () -> p(k.inspect + k.to_s + k.dup));
		t("d", () -> p(k.instance_variable_get + k.respond_to + k.name + k.freeze + k.display + k.nil + k.self + k.end + k.puts + k.loop));
		t("e", () -> {
			k.hash++;
			k.send += 2;
			k.self = 9;
			k.end = 10;
			p(k.hash + k.send + k.self + k.end);
		});
		t("f", () -> p(k.sum()));
		t("g", () -> {
			var mp = new Map<K, Int>();
			mp[k] = 1;
			p(mp[k]);
			p(Std.string(k).length > 0);
			p(Reflect.field(k, "hash"));
			var f = Reflect.fields(k);
			p(f.indexOf("hash") != -1 && f.indexOf("initialize") != -1);
		});
	}
}

// Area fixture: Map with String, Int, object, and enum keys: get, set, exists, remove, iteration, copy, and compound assignment. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
import haxe.ds.StringMap;
import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import haxe.ds.EnumValueMap;

enum K {
	A;
	B(i:Int);
}

class O {
	public var n:Int;

	public function new(n)
		this.n = n;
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
		t("basic", () -> {
			var m = new Map<String, Int>();
			m.set("a", 1);
			m["b"] = 2;
			p(m.get("a"));
			p(m["b"]);
			p(m.get("z"));
			p(m["z"]);
			p(m.exists("a"));
			p(m.exists("z"));
			p(m.remove("a"));
			p(m.remove("a"));
			p(m.exists("a"));
			p([for (k in m.keys()) k]);
			p([for (v in m) v]);
			p(Lambda.count(m));
		});
		t("order", () -> {
			var m = new Map<Int, String>();
			for (i in [1, 2, 3])
				m[i] = "v" + i;
			var ks = [for (k in m.keys()) k];
			ks.sort((a, b) -> a - b);
			p(ks);
			var vs = [for (k => v in m) k + v];
			vs.sort(Reflect.compare);
			p(vs);
		});
		t("nullval", () -> {
			var m = new Map<String, Null<Int>>();
			m["a"] = null;
			p(m.exists("a"));
			p(m["a"]);
			p(m.get("b"));
			p(m["a"] == null);
		});
		t("intkey", () -> {
			var m = new IntMap<String>();
			m.set(1, "a");
			m.set(-1, "b");
			m.set(0, "z");
			p(m.get(1) + m.get(-1) + m.get(0));
			p(m.exists(2));
			var d:Dynamic = 1;
			p(m.get(d));
		});
		t("keytypes", () -> {
			var m = new Map<String, Int>();
			m["1"] = 1;
			p(m.exists("1"));
			var im = new Map<Int, Int>();
			im[1] = 5;
			p(im.exists(1));
			p(im[1]);
			var fk = 1.0;
			p(im.exists(Std.int(fk)));
		});
		t("objkey", () -> {
			var a = new O(1);
			var b = new O(1);
			var m = new Map<O, String>();
			m[a] = "a";
			m[b] = "b";
			p(m[a] + m[b]);
			p(m.exists(new O(1)));
			p(Lambda.count(m));
			m.remove(a);
			p(m.exists(a));
		});
		t("arrkey", () -> {
			var k1 = [1];
			var k2 = [1];
			var m = new ObjectMap<Array<Int>, String>();
			m.set(k1, "a");
			p(m.exists(k2));
			p(m.get(k1));
			k1.push(2);
			p(m.get(k1));
		});
		t("enumkey", () -> {
			var m = new Map<K, String>();
			m[A] = "a";
			m[B(1)] = "b1";
			m[B(2)] = "b2";
			p(m[A]);
			p(m[B(1)]);
			p(m[B(2)]);
			p(m.exists(B(3)));
			p([for (k in m.keys()) Std.string(k)]);
		});
		t("literal", () -> {
			var m = ["x" => 1, "y" => 2];
			p(m["x"] + m["y"]);
			var e:Map<String, Int> = [];
			p(Lambda.count(e));
			var n = [1 => [1 => "deep"]];
			p(n[1][1]);
		});
		t("copy", () -> {
			var m = ["a" => 1];
			var c = m.copy();
			c["b"] = 2;
			p(m.exists("b"));
			p(c.exists("a"));
			m.clear();
			p(Lambda.count(m));
			p(Lambda.count(c));
		});
		t("iter-mod", () -> {
			var m = ["a" => 1, "b" => 2, "c" => 3];
			for (k in [for (k in m.keys()) k])
				if (m[k] == 2)
					m.remove(k);
			var ks = [for (k in m.keys()) k];
			ks.sort(Reflect.compare);
			p(ks);
		});
		t("kv", () -> {
			var m = ["a" => 1];
			for (k => v in m)
				p(k + "=" + v);
			var it = m.keyValueIterator();
			var e = it.next();
			p(e.key + e.value);
			p(it.hasNext());
		});
		t("dyn", () -> {
			var m:Map<String, Dynamic> = ["a" => 1, "b" => "s", "c" => [1], "d" => null];
			p(m["a"] + 1);
			p(m["b"] + "x");
			p(m["c"].length);
			p(m["d"]);
		});
		t("compound", () -> {
			var m = ["a" => 1];
			m["a"] += 5;
			p(m["a"]);
			m["a"]++;
			p(m["a"]);
			var m2 = ["k" => [1]];
			m2["k"].push(2);
			p(m2["k"]);
			var cnt = new Map<String, Int>();
			for (w in ["x", "y", "x"])
				cnt[w] = (cnt.exists(w) ? cnt[w] : 0) + 1;
			p(cnt["x"]);
		});
		t("imap", () -> {
			var m:haxe.Constraints.IMap<String, Int> = new StringMap<Int>();
			m.set("q", 1);
			p(m.get("q"));
			var mm:Map<String, Int> = new StringMap<Int>();
			p(mm.exists("q"));
		});
		t("strkeys", () -> {
			var m = new Map<String, Int>();
			for (k in ["", " ", "null", "nil", "é", "a.b", "__id__", "class", "length"])
				m[k] = k.length;
			var ks = [for (k in m.keys()) k];
			ks.sort(Reflect.compare);
			p(ks.join("|"));
			p(m["class"]);
			p(m[""]);
			p(m["length"]);
		});
		t("da", () -> {
			var d:haxe.DynamicAccess<Int> = {};
			d["a"] = 1;
			d.set("b", 2);
			p(d.get("a"));
			p(d["b"]);
			p(d.exists("c"));
			p(d["c"]);
			var ks = d.keys();
			ks.sort(Reflect.compare);
			p(ks);
			d.remove("a");
			p(d.exists("a"));
			var o:Dynamic = d;
			p(o.b);
		});
		t("enumvmap", () -> {
			var m = new EnumValueMap<K, Int>();
			m.set(B(5), 1);
			p(m.get(B(5)));
			p(m.exists(A));
		});
		t("mapfn", () -> {
			var m = [1 => 2, 3 => 4];
			var s = 0;
			for (k in m.keys())
				s += k;
			for (v in m.iterator())
				s += v;
			p(s);
			p(Lambda.array(m).length);
		});
	}
}

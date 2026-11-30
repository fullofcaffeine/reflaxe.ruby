// Area fixture: short-circuit `&&`, `||`, and ternaries, with side effects in the operands. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
enum E {
	A;
	B(i:Int);
	C(s:String, e:E);
}

class Main {
	static var log:Array<String> = [];

	static function t(s:String):Bool {
		log.push(s);
		return true;
	}

	static function f(s:String):Bool {
		log.push(s);
		return false;
	}

	static function flush(tag:String) {
		Sys.println(tag + ": " + log.join(" "));
		log = [];
	}

	static function sw(e:E, n:Int):String {
		return switch (e) {
			case A: switch (n) {
					case 0: "A0";
					case 1 | 2: "A12";
					default: "A?";
				}
			case B(i): if (i > n) "Bgt" else if (i == n) "Beq" else "Blt";
			case C(s, inner): s + ":" + switch (inner) {
					case A: "a";
					case B(i) if (i > 5): "big" + i;
					case B(i): "small" + i;
					case C(_, _): "deep";
				}
		};
	}

	static function main() {
		var x = 0;
		var b;
		b = f("1") && t("2");
		flush("and");
		b = t("1") || t("2");
		flush("or");
		b = (f("a") || t("b")) && (t("c") || f("d")) && !f("e");
		flush("mix");
		Sys.println(b);
		if (f("p") && (x = 5) > 0) {}
		Sys.println(x);
		if (t("p") && (x = 6) > 0) {}
		Sys.println(x);
		if (t("p") || (x = 7) > 0) {}
		Sys.println(x);
		var y = (x > 3) ? (x = 100) : (x = 200);
		Sys.println('$x $y');
		var z = if (x == 100) {
			x++;
			x * 2;
		} else {
			x--;
			x * 3;
		};
		Sys.println(z);
		var q = {
			var tmp = z + 1;
			tmp * 2;
		};
		Sys.println(q);
		var s = (x > 0 ? "pos" : x < 0 ? "neg" : "zero") + (z > 0 ? "!" : "?");
		Sys.println(s);
		Sys.println(sw(A, 0) + sw(A, 2) + sw(A, 9) + sw(B(1), 2) + sw(B(2), 2) + sw(B(3), 2) + sw(C("x", A), 0) + sw(C("y", B(9)), 0) + sw(C("z", B(1)), 0)
			+ sw(C("w", C("", A)), 0));
		var n = 3;
		var r = switch (n) {
			case 1: "one";
			case v if (v % 2 == 1): "odd" + v;
			case _: "even";
		};
		Sys.println(r);
		var arr = [for (i in 0...5) if (i % 2 == 0) i * i else -i];
		Sys.println(arr);
		var k = 1 + (if (n > 2) 10 else 20) + (switch (n) {
			case 3: 100;
			default: 200;
		});
		Sys.println(k);
		function side():Int {
			log.push("side");
			return 1;
		}
		var nn:Null<Int> = null;
		var v2 = nn != null && nn > side() ? "y" : "n";
		flush("nullguard");
		Sys.println(v2);
		var cnt = 0;
		var w = (cnt++ > 0) || (cnt++ > 0) || (cnt++ > 5);
		Sys.println('$w $cnt');
		var str:String = null;
		Sys.println(str == null || str.length == 0);
		var tr = try {
			if (n == 3)
				throw "bang";
			1;
		} catch (e:String) {
			e.length;
		};
		Sys.println(tr);
		Sys.println(foo(true) + foo(false));
		var u = !(n > 2 && n < 10) ? 1 : n >= 3 ? 2 : 3;
		Sys.println(u);
		var blockv = {
			log.push("b1");
			var h = 2;
			{
				log.push("b2");
				h * 21;
			}
		};
		flush("blk");
		Sys.println(blockv);
	}

	static function foo(b:Bool):Int {
		var r = b ? {var a = 1; a + 1;} : {var a = 10; a + 10;};
		return r;
	}
}

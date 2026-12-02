// Checks a postfix ++ or -- that is the value of a switch branch. The value is the one from before the update; Ruby gave the new value. The switch subject is not a constant, so Haxe cannot fold the switch.
// Covers a local, a class field, an array element, a structure field, a Float, a branch that is a block, a nested switch, an enum subject, a switch that is a return value or an argument, the prefix
// forms, which give the new value, and the same step as the value of a try or catch body, which had the same fault. From haxe_ruby-jlqg.25.
enum Shape {
	Dot;
	Line(length:Int);
}

class Counter {
	public var n:Int;

	public static var total:Int = 100;

	public function new(n:Int) {
		this.n = n;
	}

	public function take(kind:Int):Int {
		return switch (kind) {
			case 1: n++;
			case 2: n--;
			default: ++n;
		}
	}
}

class Main {
	static function ret(n:Int):Int {
		return n;
	}

	static function show(label:String, value:Dynamic, after:Dynamic) {
		Sys.println(label + " " + Std.string(value) + " " + Std.string(after));
	}

	static function pick(lim:Int, shape:Shape):Int {
		var z = 20;
		return switch (shape) {
			case Dot: z++;
			case Line(length): length + lim;
		}
	}

	static function main() {
		var lim = ret(3);

		var z = 5;
		var s = switch (lim) {
			case 3: z++;
			default: z--;
		};
		show("local-inc", s, z);

		var s2 = switch (lim + 1) {
			case 3: z++;
			default: z--;
		};
		show("local-dec", s2, z);

		var s3 = switch (lim) {
			case 3: ++z;
			default: --z;
		};
		show("local-prefix", s3, z);

		var counter = new Counter(lim);
		show("field-inc", counter.take(1), counter.n);
		show("field-dec", counter.take(2), counter.n);
		show("field-prefix", counter.take(lim), counter.n);

		var s4 = switch (lim) {
			case 3: Counter.total++;
			default: Counter.total--;
		};
		show("static", s4, Counter.total);

		var items = [10, 20, 30];
		var s5 = switch (lim) {
			case 3: items[ret(1)]++;
			default: items[0]--;
		};
		show("array", s5, items[1]);

		var point = {x: lim, y: 0};
		var s6 = switch (point.x) {
			case 3: point.y--;
			default: point.y++;
		};
		show("structure", s6, point.y);

		var f = 1.5;
		var s7 = switch (lim) {
			case 3: f++;
			default: f--;
		};
		show("float", s7 == 1.5, f == 2.5);

		var s8 = switch (lim) {
			case 3:
				Sys.println("block branch");
				z++;
			default:
				z--;
		};
		show("block", s8, z);

		var s9 = switch (lim) {
			case 3:
				switch (z) {
					case 6: z--;
					default: z++;
				}
			default: 0;
		};
		show("nested", s9, z);

		show("enum-dot", pick(lim, Dot), 0);
		show("enum-line", pick(lim, Line(lim)), 0);

		var w = 7;
		show("argument", switch (lim) {
			case 3: w++;
			default: w--;
		}, w);

		var text = "k" + lim;
		var s10 = switch (text) {
			case "k3": w--;
			case _: w++;
		};
		show("string-subject", s10, w);

		var s11 = if (lim == 3) z++ else z--;
		show("if", s11, z);

		var s12 = try z++ catch (e:Dynamic) 0;
		show("try", s12, z);

		var s13 = try {
			if (lim == 3) {
				throw "stop";
			}
			z++;
		} catch (e:Dynamic)
			z--;
		show("catch", s13, z);

		var s14 = try switch (lim) {
			case 3: z++;
			default: z--;
		} catch (e:Dynamic)
			0;
		show("try-switch", s14, z);

		var arrow = () -> switch (lim) {
			case 3: z++;
			default: z--;
		};
		show("arrow", arrow(), z);

		var list = [
			for (i in 0...lim)
				switch (i) {
					case 1:
						z++;
					default:
						z--;
				}
		];
		show("comprehension", list.join(","), z);

		switch (lim) {
			case 3:
				z++;
			default:
				z--;
		}
		show("statement", 0, z);
	}
}

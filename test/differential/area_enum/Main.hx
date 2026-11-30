// Area fixture: enum construction, pattern matching (nested, guards, or-patterns), and enum printing. Each case here matches the interpreter under both
// profiles, so the fixture protects them all against a regression. From the 2026-11-29 compiler review.
enum Tree {
	Leaf(v:Int);
	Node(l:Tree, r:Tree);
	Empty;
}

enum Opt<T> {
	Some(v:T);
	None;
}

enum Color {
	Red;
	Green;
	Rgb(r:Int, g:Int, b:Int);
}

class Main {
	static function sum(t:Tree):Int
		return switch (t) {
			case Leaf(v): v;
			case Node(l, r): sum(l) + sum(r);
			case Empty: 0;
		};

	static function desc(t:Tree):String
		return switch (t) {
			case Node(Leaf(a), Leaf(b)) if (a == b): 'twin$a';
			case Node(Leaf(a), Leaf(b)): 'pair$a,$b';
			case Node(Empty, r) | Node(r, Empty): 'half(' + desc(r) + ')';
			case Node(Node(_, _), _): 'leftdeep';
			case Node(_, _): 'node';
			case Leaf(v) if (v < 0): 'neg';
			case Leaf(0): 'zero';
			case Leaf(v): 'leaf$v';
			case Empty: 'empty';
		};

	static function main() {
		var t = Node(Node(Leaf(1), Leaf(2)), Node(Leaf(3), Empty));
		Sys.println(sum(t));
		for (x in [
			t,
			Node(Leaf(1), Leaf(1)),
			Node(Leaf(1), Leaf(2)),
			Node(Empty, Leaf(5)),
			Node(Leaf(5), Empty),
			Node(Leaf(1), Node(Empty, Empty)),
			Leaf(-1),
			Leaf(0),
			Leaf(7),
			Empty
		])
			Sys.println(desc(x));
		var v = 99;
		var r = 5;
		var o:Opt<Int> = Some(1);
		switch (o) {
			case Some(v):
				Sys.println("in " + v);
			case None:
		}
		Sys.println("out " + v);
		var c = Rgb(1, 2, 3);
		switch (c) {
			case Rgb(r, g, b):
				Sys.println(r + g + b);
				r = 50;
				Sys.println(r);
			default:
		}
		Sys.println(r);
		var oo:Opt<Opt<Int>> = Some(Some(3));
		Sys.println(switch (oo) {
			case Some(Some(v)) if (v > 5): "big";
			case Some(Some(v)): "v" + v;
			case Some(None): "sn";
			case None: "n";
		});
		oo = Some(None);
		Sys.println(switch (oo) {
			case Some(Some(v)): "v" + v;
			case Some(None): "sn";
			case None: "n";
		});
		Sys.println(Red == Red);
		Sys.println(Red == Green);
		Sys.println(Type.enumEq(Rgb(1, 2, 3), Rgb(1, 2, 3)));
		Sys.println(Type.enumEq(Rgb(1, 2, 3), Rgb(1, 2, 4)));
		Sys.println(Type.enumIndex(Green));
		Sys.println(Type.enumIndex(c));
		Sys.println(Type.enumConstructor(c));
		Sys.println(Type.enumParameters(c));
		Sys.println(Type.getEnumConstructs(Color));
		Sys.println(Type.createEnum(Color, "Rgb", [9, 8, 7]));
		Sys.println(Type.createEnumIndex(Color, 1));
		Sys.println(Type.allEnums(Color));
		Sys.println(c.match(Rgb(1, _, _)));
		Sys.println(c.match(Red));
		Sys.println(c.getName() + c.getIndex() + c.getParameters());
		var pair = [Some(1), None];
		Sys.println(switch (pair) {
			case [Some(a), None]: "sa" + a;
			case [_, _]: "two";
			case _: "other";
		});
		var tup = switch ([1, 2]) {
			case [1, x]: x * 10;
			case [_, _]: 0;
			case _: -1;
		};
		Sys.println(tup);
		var st = "hello";
		Sys.println(switch (st) {
			case "hi" | "hello": "greet";
			case x if (x.length > 3): "long";
			default: "short";
		});
		var obj = {name: "n", age: 3};
		Sys.println(switch (obj) {
			case {name: "n", age: a} if (a > 2): "match" + a;
			case {name: nm}: nm;
		});
		var d = switch (c) {
			case Red | Green: 1;
			case Rgb(x, _, _) | Rgb(_, x, _) if (x == 2): 2;
			case _: 3;
		};
		Sys.println(d);
		var e2:Color = Green;
		var res = 0;
		switch (e2) {
			case Red:
				res = 1;
			case Green:
				res = 2;
				switch (c) {
					case Rgb(r2, _, _): res += r2;
					default: res = -1;
				}
			default:
				res = 3;
		}
		Sys.println(res);
		var f = function(c:Color) return switch c {
			case Rgb(r, g, b): r;
			default: -1;
		};
		Sys.println(f(c) + f(Red));
		var arrp = [1, 2, 3, 4];
		Sys.println(switch (arrp) {
			case [a, b, _, _] if (a + b == 3): "ab3";
			case []: "empty";
			case _: "o";
		});
		var nul:Null<Int> = null;
		Sys.println(switch (nul) {
			case null: "null";
			case 1: "one";
			case _: "o";
		});
		var ex = switch (3.5) {
			case 3.5: "f";
			default: "nf";
		};
		Sys.println(ex);
		var bs = switch (true) {
			case true: "T";
			case false: "F";
		};
		Sys.println(bs);
	}
}

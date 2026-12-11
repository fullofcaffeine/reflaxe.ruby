// Differential fixture: how an enum `switch` binds constructor arguments. Haxe extracts each argument into a temporary and then copies it into the
// pattern variable; the Ruby output reads the argument straight into the pattern variable when that keeps the value the same, and drops an extraction
// that nothing reads. This fixture pins the behaviour of every shape that rule touches: each constructor arity, nested patterns, guards that fall back
// to another arm, two pattern variables of one name or of different names for the same argument, a pattern variable that the arm reassigns, closures
// that capture a pattern variable (also inside a loop), a switch in value position, a `Null<T>` subject, constructor arguments that are enums or
// functions, std Option and Either, and enum equality and reflection. From haxe_ruby-xq5l.10.
import haxe.ds.Either;
import haxe.ds.Option;

enum Shape {
	Dot;
	Circle(radius:Float);
	Rect(width:Int, height:Int);
	Tri(a:Int, b:Int, c:Int);
	Poly(points:Array<Int>, closed:Bool, label:String, tag:Null<String>);
}

enum Tree {
	Leaf(v:Int);
	Node(l:Tree, r:Tree);
	Empty;
}

enum Action {
	Run(f:Int->Int);
	Wrap(inner:Shape, scale:Int);
	Chain(first:Action, second:Action);
	Stop;
}

enum Box<T> {
	Full(value:T);
	Hollow;
}

class Holder {
	public var shape:Shape;

	public function new(shape:Shape) {
		this.shape = shape;
	}

	public function describe():String {
		return switch (shape) {
			case Circle(radius): "held circle " + radius;
			case Rect(w, h): "held rect " + (w * h);
			default: "held other";
		}
	}
}

class Main {
	static function area(s:Shape):Float {
		return switch (s) {
			case Dot: 0;
			case Circle(radius): radius * radius * 3;
			case Rect(width, height): width * height;
			case Tri(a, b, c): a + b + c;
			case Poly(points, closed, label, tag): points.length + (closed ? 100 : 0) + label.length + (tag == null ? 0 : tag.length);
		}
	}

	static function arityStatement(s:Shape):Void {
		switch (s) {
			case Dot:
				Sys.println("stmt dot");
			case Circle(r):
				Sys.println("stmt circle " + r);
			case Rect(w, _):
				Sys.println("stmt rect width " + w);
			case Tri(_, b, _):
				Sys.println("stmt tri b " + b);
			case Poly(_, _, label, _):
				Sys.println("stmt poly " + label);
		}
	}

	static function guarded(t:Tree):String {
		return switch (t) {
			case Leaf(v) if (v < 0): "neg" + v;
			case Leaf(0): "zero";
			case Leaf(v) if (v > 100): "big" + v;
			case Leaf(v): "leaf" + v;
			case Node(Leaf(a), Leaf(b)) if (a == b): "twin" + a;
			case Node(Leaf(a), Leaf(b)): "pair" + a + "," + b;
			case Node(Empty, x) | Node(x, Empty): "half(" + guarded(x) + ")";
			case Node(Node(_, _), _): "leftdeep";
			case Node(_, _): "node";
			case Empty: "empty";
		}
	}

	// Two different pattern variables bind the same argument in different arms.
	static function renamed(t:Tree):String {
		return switch (t) {
			case Leaf(small) if (small < 10): "small" + small;
			case Leaf(large): "large" + large;
			default: "not a leaf";
		}
	}

	static function fallthrough(s:Shape):String {
		switch (s) {
			case Circle(r) if (r > 1):
				return "wide circle " + r;
			case Rect(w, h) if (w == h):
				return "square " + w;
			default:
				return "fell through";
		}
	}

	static function reassigned(s:Shape):Int {
		switch (s) {
			case Rect(w, h):
				w = w * 10;
				h += 1;
				return w + h;
			case Tri(a, b, c):
				var total = a;
				a = 0;
				return total + a + b + c;
			default:
				return -1;
		}
	}

	// The arm reassigns the switched variable after binding; the pattern variable keeps the old argument.
	static function subjectChanged(s:Shape):String {
		switch (s) {
			case Circle(r):
				s = Rect(1, 2);
				return "was circle " + r + ", now " + Std.string(s);
			default:
				return "unchanged";
		}
	}

	static function nullable(s:Null<Shape>):String {
		return switch (s) {
			case null: "null shape";
			case Circle(r): "nullable circle " + r;
			case _: "nullable other";
		}
	}

	static function nullableDefault(s:Null<Shape>):String {
		return switch (s) {
			case Circle(r): "nd circle " + r;
			default: "nd default";
		}
	}

	static function nonNullSubject(s:Shape):String {
		return switch (s) {
			case Circle(r): "nn circle " + r;
			default: "nn default";
		}
	}

	static function act(a:Action, x:Int):Int {
		return switch (a) {
			case Run(f): f(x);
			case Wrap(Circle(r), scale): Std.int(r) * scale;
			case Wrap(Rect(w, h), scale) if (scale > 1): (w + h) * scale;
			case Wrap(inner, scale): Std.int(area(inner)) + scale;
			case Chain(first, second): act(second, act(first, x));
			case Stop: x;
		}
	}

	static function boxed<T>(b:Box<T>, fallback:T):T {
		return switch (b) {
			case Full(value): value;
			case Hollow: fallback;
		}
	}

	static function option(o:Option<Int>):String {
		return switch (o) {
			case Some(v) if (v % 2 == 0): "even " + v;
			case Some(v): "odd " + v;
			case None: "none";
		}
	}

	static function either(e:Either<String, Int>):String {
		return switch (e) {
			case Left(message): "left " + message;
			case Right(count): "right " + (count + 1);
		}
	}

	static function makeShape(n:Int):Shape {
		return n % 2 == 0 ? Circle(n) : Rect(n, n + 1);
	}

	static function main() {
		var shapes = [
			Dot,
			Circle(2),
			Rect(3, 4),
			Tri(1, 2, 3),
			Poly([1, 2, 3], true, "abc", null),
			Poly([], false, "", "t")
		];
		for (s in shapes) {
			Sys.println(area(s));
			arityStatement(s);
			Sys.println(fallthrough(s));
			Sys.println(reassigned(s));
			Sys.println(subjectChanged(s));
			Sys.println(nonNullSubject(s));
			Sys.println(new Holder(s).describe());
		}
		Sys.println(fallthrough(Circle(5)));
		Sys.println(fallthrough(Rect(2, 2)));

		for (t in [
			Leaf(-3),
			Leaf(0),
			Leaf(500),
			Leaf(7),
			Node(Leaf(1), Leaf(1)),
			Node(Leaf(1), Leaf(2)),
			Node(Empty, Leaf(5)),
			Node(Leaf(5), Empty),
			Node(Node(Empty, Empty), Leaf(1)),
			Node(Leaf(1), Node(Empty, Empty)),
			Empty
		]) {
			Sys.println(guarded(t));
			Sys.println(renamed(t));
		}

		// Closures created in case arms capture the pattern variable of their own pass.
		var getters:Array<Void->String> = [];
		for (s in shapes) {
			switch (s) {
				case Circle(r):
					getters.push(() -> "captured circle " + r);
				case Rect(w, h):
					getters.push(() -> "captured rect " + w + "x" + h);
				default:
			}
		}
		for (g in getters) {
			Sys.println(g());
		}
		var counter = switch (makeShape(3)) {
			case Rect(w, h):
				var count = w;
				() -> {
					count += h;
					count;
				}
			default:
				() -> 0;
		};
		Sys.println(counter());
		Sys.println(counter());

		// Switches in value position: argument, binary operand, variable initializer, and ternary.
		Sys.println("value " + switch (makeShape(4)) {
			case Circle(r): r;
			default: -1.0;
		});
		var sum = (switch (makeShape(1)) {
			case Rect(w, h): w + h;
			default: 0;
		}) + 10;
		Sys.println(sum);
		var label = makeShape(2).match(Circle(_)) ? "is circle" : "not circle";
		Sys.println(label);

		Sys.println(nullable(null));
		Sys.println(nullable(Circle(1.5)));
		Sys.println(nullable(Dot));
		Sys.println(nullableDefault(null));
		Sys.println(nullableDefault(Circle(2.5)));
		Sys.println(nullableDefault(Rect(1, 1)));
		// A null subject whose type is not Null<T> still fails, as on every Haxe target, instead of taking the default arm.
		var missing:Shape = null;
		try {
			Sys.println(nonNullSubject(missing));
		} catch (e:Dynamic) {
			Sys.println("null subject threw");
		}

		var double = Run(x -> x * 2);
		Sys.println(act(double, 21));
		Sys.println(act(Wrap(Circle(3), 4), 0));
		Sys.println(act(Wrap(Rect(2, 3), 2), 0));
		Sys.println(act(Wrap(Rect(2, 3), 1), 0));
		Sys.println(act(Wrap(Dot, 9), 0));
		Sys.println(act(Chain(double, Chain(Run(x -> x + 1), Stop)), 5));
		Sys.println(act(Stop, 8));

		Sys.println(boxed(Full("text"), "fallback"));
		Sys.println(boxed(Hollow, "fallback"));
		Sys.println(boxed(Full(Circle(1)), Dot));

		Sys.println(option(Some(4)));
		Sys.println(option(Some(5)));
		Sys.println(option(None));
		Sys.println(either(Left("oops")));
		Sys.println(either(Right(41)));

		// The outer variable keeps its value after an arm binds a pattern variable of the same name.
		var r = 99.0;
		switch (makeShape(6)) {
			case Circle(r):
				Sys.println("inner r " + r);
			default:
		}
		Sys.println("outer r " + r);

		// Equality and reflection still see the same enum values.
		var rect = Rect(3, 4);
		Sys.println(rect.equals(Rect(3, 4)));
		Sys.println(Type.enumEq(rect, Rect(3, 4)));
		Sys.println(Type.enumEq(rect, Rect(4, 3)));
		Sys.println(Type.enumEq(Wrap(Circle(1), 2), Wrap(Circle(1), 2)));
		Sys.println(Type.enumIndex(rect));
		Sys.println(Type.enumIndex(Dot));
		Sys.println(Type.enumConstructor(rect));
		Sys.println(Type.enumParameters(rect));
		Sys.println(Type.enumParameters(Dot));
		Sys.println(Type.enumParameters(Poly([1], false, "p", null)).length);
		Sys.println(Type.createEnum(Shape, "Tri", [7, 8, 9]));
		Sys.println(area(Type.createEnumIndex(Shape, 2, [5, 6])));
		Sys.println(Type.getEnumConstructs(Shape));
		Sys.println(Dot == Dot);
		Sys.println(Std.string(rect));
		Sys.println(Std.string(Chain(Stop, Wrap(Dot, 1))));
		Sys.println(rect.getIndex() + rect.getName());
	}
}

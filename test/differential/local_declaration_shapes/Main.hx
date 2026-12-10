// Locals that Haxe declares first and assigns later, and blocks that only
// carry a value through an inline abstract constructor. The compiler leaves
// out the `local = nil` line when the next mention of the local is a plain
// assignment (RubyLocalDeclarations), and prints an identity block as its
// value (RubyIdentityCarrier). These cases check that each shape still runs
// as on the interpreter, including the ones that must keep the declaration.
abstract Segment(String) to String {
	public inline function new(value:String) {
		this = value;
	}

	@:from
	public static inline function fromString(value:String):Segment {
		return new Segment(value);
	}
}

class Main {
	static var flag = true;
	static var limit = 3;

	static function path(segment:Segment):String {
		return "/files/" + segment;
	}

	static function main() {
		// Declared, then assigned: no `nil` line is needed.
		var a:Int;
		a = 1;
		var b:String;
		b = "two";
		Sys.println(a + " " + b);

		// An object literal that Haxe splits into one local per field.
		var locals = {name: "Ada", count: 3};
		Sys.println(locals.name + ":" + locals.count);

		// A closure that reads the local before its first assignment keeps the declaration.
		var late:Null<Int> = null;
		var read = () -> late;
		late = 5;
		Sys.println(read());

		// A conditional assignment keeps the declaration.
		var chosen:Int;
		if (flag) {
			chosen = 10;
		} else {
			chosen = 20;
		}
		Sys.println(chosen);

		// An assignment that reads the local keeps the declaration.
		var counter:Null<Int> = null;
		counter = counter == null ? 1 : counter + 1;
		Sys.println(counter);

		// A local declared in a loop body is new in every pass.
		var fns:Array<() -> Int> = [];
		for (i in 0...limit) {
			var doubled:Int;
			doubled = i * 2;
			fns.push(() -> doubled);
		}
		Sys.println([for (f in fns) f()]);

		// A block value that declares and assigns a local.
		var total = {
			var t:Int;
			t = 3;
			t * 2;
		};
		Sys.println(total);

		// An inline abstract constructor in argument position.
		Sys.println(path("docs/readme"));
		Sys.println(path(new Segment("a/b")));

		// A recursive local function keeps its block: its body calls itself.
		var fact:Int->Int = null;
		fact = n -> n <= 1 ? 1 : n * fact(n - 1);
		Sys.println(fact(5));
	}
}

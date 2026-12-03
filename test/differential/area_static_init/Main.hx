// Area fixture: static initialization order across files. Haxe initializes the static variables of every class before main, each class after the classes
// that its initializers use. The cases: a class that sorts before its dependency, a chain, a dependency through a static function, two classes in one
// module, an initializer that calls its own class, a base class that creates its subclass, two classes that use each other, an instance method that
// creates a class from a later file, packages, an enum, private types nested in a class that has a superclass, and a static initializer that names such a
// private enum. Each case matches the interpreter under both profiles. For beads haxe_ruby-jlqg.12 and haxe_ruby-jlqg.47.
class Main {
	static var boot:Int = Journal.note("Main.boot", 1);

	static function main() {
		Sys.println(Journal.lines.join(","));
		Sys.println(Early.b);
		Sys.println(Chain.a);
		Sys.println(Total.value);
		Sys.println(Pair.shared.name + " " + Pair.count);
		Sys.println(Selfie.inst.n + " " + Selfie.twice);
		Sys.println(ZBase.registry.length + " " + ZBase.registry[0].label());
		Sys.println(CycA.x + " " + CycA.k + " " + CycB.y);
		Sys.println(Deep.value);
		Sys.println(pkg.Util.greeting + " " + pkg.sub.Leaf.tag);
		Sys.println(Std.string(Shapes.first) + " " + Shapes.all.length);
		Sys.println(new Nested().run());
		Sys.println(Machine.describe() + " " + pkg.Gear.describe());
		Sys.println(boot);
	}
}

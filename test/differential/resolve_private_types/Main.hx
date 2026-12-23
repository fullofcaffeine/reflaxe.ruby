// `Type.resolveClass` and `Type.resolveEnum` by the Haxe name of a type whose Ruby constant is
// spelled in another way (bead haxe_ruby-jlqg.114): a private type, one in a module of its own
// because the class extends it, and a type with a reserved Ruby name. They gave null before.
class Main {
	static function main() {
		new zoo.Dog();
		new Queue();
		new Local();
		Sys.println(data.Big_Name.v + " " + Signal.Red);
		for (name in [
			"zoo._Dog.Animal",
			"_Cat.Helper",
			"_Main.Local",
			"zoo.Dog",
			"Cat",
			"Queue",
			"data.Big_Name",
			"Nope",
			"BigName",
			"zoo._Dog.Nope",
			"zoo.Animal",
			"_Dog.Animal"
		]) {
			var found = Type.resolveClass(name);
			Sys.println(name + " " + (found == null ? "null" : Type.getClassName(found)));
		}
		for (name in ["zoo._Dog.Mode", "zoo.Mode", "Signal"]) {
			var found = Type.resolveEnum(name);
			Sys.println(name + " " + (found == null ? "null" : Type.getEnumName(found)));
		}
		Sys.println(Type.resolveClass(Type.getClassName(Cat.helper())) == Cat.helper());
		Sys.println(Type.resolveClass(Type.getClassName(zoo.Dog.base())) == zoo.Dog.base());
		Sys.println(Std.isOfType(Type.createInstance(Type.resolveClass("_Cat.Helper"), []), Cat.helper()));
		Sys.println(Std.string(zoo.Dog.mode()));
	}
}

private class Local {
	public function new() {}
}

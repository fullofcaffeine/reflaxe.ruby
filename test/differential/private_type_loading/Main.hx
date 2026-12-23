// Private types of a module and the order in which Ruby loads them (beads haxe_ruby-jlqg.58, .109).
// A private type is nested in the class of its module (`Helper` of `Nested.hx` is `Nested::Helper`),
// and its file reopens that class. Ruby raises "superclass mismatch" when the file loads before
// the class line that names a superclass. A private base class cannot be nested at all: Ruby
// needs it to create the owner. The private types of such a module are in a module of their own.
// `scripts/ci/ruby-loader-smoke.js` also requires each class file on its own.
import zoo.Dog;
import zoo.Kennel;

// Main itself extends a private class.
private class Program {
	final name:String;

	public function new(name:String) {
		this.name = name;
	}

	public function title():String {
		return "program " + name;
	}
}

class Main extends Program {
	static function main() {
		Sys.println(new Main("main").title());

		// A private base class, its private base class, and a private interface.
		var dog = new Dog();
		Sys.println(dog.name());
		Sys.println(Dog.kinds());
		Sys.println(Dog.puppyName());
		Sys.println(Type.getClassName(Type.getSuperClass(Dog)));
		Sys.println(Type.getClassName(Type.getClass(dog)));

		// A class with a private interface and a superclass from another module.
		var kennel = new Kennel(dog);
		Sys.println(kennel.label() + " " + kennel.count());
		Sys.println(Kennel.describe(kennel));

		// A public typedef of a private class is the base class of a class in another module.
		Sys.println(new Cat().sound());

		// The name of the extra module is taken by a public type.
		Sys.println(new Taken().value() + " " + TakenPrivate.VALUE);

		// Owners that are an enum, an abstract, and an interface.
		Sys.println(Lamp.LampUse.next(Red));
		Sys.println(new Meters(3).show());
		Sys.println(Plan.PlanUse.first().run());

		// Static initializers that need a private type of a class with a superclass.
		Sys.println(Station.opened + " " + Station.mode() + " " + Station.last.run());
	}
}

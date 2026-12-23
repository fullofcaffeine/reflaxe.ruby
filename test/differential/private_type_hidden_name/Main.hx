// A class with a superclass has a private type that hides a root class (`Std`), and a static
// initializer that needs another private type. The class body lost the `require` of that type, and
// Ruby raised NameError. Found next to bead haxe_ruby-jlqg.114.
class Main {
	static function main() {
		Sys.println(Tower.mode + " " + Tower.count + " " + Tower.own());
	}
}

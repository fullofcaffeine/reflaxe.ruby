// Pure Ruby fixture for the warm compile-server parity gate
// (`npm run test:warm-server-parity`).
//
// The gate copies this directory, edits the copy between compiles (adds,
// renames and deletes classes, edits a method body, adds and removes a
// static-initializer dependency) and checks that a compile through
// `haxe --wait` writes the same output tree as a fresh compile.
class Main {
	static function main():Void {
		Sys.println(Greeter.greet("warm"));
		Sys.println(Registry.describe());
	}
}

// Language tour: the smallest program.
//
// Demonstrates: the smallest Haxe entrypoint that can be lowered to Ruby.
// Mistake prevented: a misspelled method name.
// In plain Ruby (general knowledge): `NoMethodError` when the line runs.
// Type safety: `ruby.Prelude.puts` is an explicit static-import alias for
// `Sys.println`, so a misspelled helper fails at compile time.
// Try it: change `puts` to `putz` in `main` -> Unknown identifier : putz
// IntelliSense: editors should complete `puts` after the static import, while
// `ruby.Kernel.puts` remains available separately for exact Ruby interop.
// Ruby output: a normal `Main.main` method that prints with
// `puts("Hello from reflaxe.ruby")`: a String literal is its own Haxe text, so it
// needs no `HXRuby.stringify`. The build also emits the `hxruby` runtime and the
// Haxe standard-library files, about 50 Ruby files in total.
import ruby.Prelude.puts;

class Main {
	static function main():Void {
		puts("Hello from reflaxe.ruby");
	}
}

// Two classes without a common base whose static initializers use each other (bead haxe_ruby-jlqg.69).
// Rails output cannot load them, and test:rails-autoload checks its compile error.
class Main {
	static function main() {
		Sys.println(pair.Left.total);
		Sys.println(pair.Right.copy);
	}
}

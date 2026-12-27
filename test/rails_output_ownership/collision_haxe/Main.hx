import initializers.HxrubyAutoload;

// With `-D reflaxe_ruby_rails_output_root=config`, the imported class compiles
// to `config/initializers/hxruby_autoload.rb`, a file that the compiler also
// writes itself. The compile must stop (`RHX2039`), because one file would be
// lost.
class Main {
	static function main():Void {
		Sys.println(HxrubyAutoload.label());
	}
}

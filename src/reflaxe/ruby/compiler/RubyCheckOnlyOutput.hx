package reflaxe.ruby.compiler;

#if macro
import haxe.macro.Compiler as MacroCompiler;
import reflaxe.BaseCompiler;
import reflaxe.output.OutputManager;

/**
	The output step of a compile with `--no-output`: it checks everything and
	changes no file.

	Why: Haxe itself writes nothing with `--no-output`, but it still calls the
	callbacks after generation, where Reflaxe writes. An editor starts with such
	a compile when it opens a project, and a CI job can use it as a check. Both
	expect that no file changes.

	What it does: it takes the whole output from the compiler, because printing
	and the ownership checks of `RubyCompiler.applyOutputBoundary` report errors
	and warnings too. Then it drops the output. Reflaxe creates its own manager
	only when a compiler has none, so the pinned Reflaxe needs no patch. The
	base class only reads files before `generateFiles`, and it is the one place
	that writes or deletes them.
**/
class RubyCheckOnlyOutput extends OutputManager {
	/** Haxe has no define for the option, so the arguments of this compile tell. They include those of `.hxml` files. **/
	public static function requested():Bool {
		return MacroCompiler.getConfiguration().args.contains("--no-output");
	}

	/** Call before Reflaxe sets the output directory of `compiler`. **/
	public static function install(compiler:BaseCompiler):Void {
		if (requested()) {
			@:privateAccess compiler.output = new RubyCheckOnlyOutput(compiler);
		}
	}

	override public function generateFiles():Void {
		compiler.generateOutputIterator();
	}

	/** Nothing calls this now. It keeps the promise if a later change saves a file directly. **/
	override public function saveFile(path:String, content:reflaxe.output.StringOrBytes):Void {}
}
#end

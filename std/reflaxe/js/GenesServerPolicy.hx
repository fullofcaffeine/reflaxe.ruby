package reflaxe.js;

#if (macro && genes)
import genes.Genes;
import haxe.macro.Context;
import haxe.macro.Type;

/**
	Makes Genes write every module on each compile through the Haxe compile
	server (`haxe --wait`, `haxe --connect`), as a fresh compile does.

	Why: Genes marks each type with `@:genes.generate` before it generates, and
	writes a module only when one of its types has exactly one mark. The server
	keeps the typed modules and their marks between compiles, so an unchanged
	type has two marks in the next compile and Genes skips its module. The
	module that an earlier compile wrote is then not always right: with dead
	code elimination its content depends on what the other modules use. After
	the output directory is emptied, the module is missing.

	What it does: it removes the marks of earlier compiles after typing, which is
	before Genes sets its own. A fresh compile has no such marks, so its output
	does not change. Genes also keeps the output extension of the last compile
	for its dynamic imports; this puts the default of a fresh compile back.

	`rails.macros.HotwireContractMacro.enable()` calls this, because the
	`railshx.client` library of each generated app already names that macro.
	`lib/hxruby/tasks.rb` serves only client builds that do. The `client`
	scenario of `npm run test:warm-server-parity` compares both outputs.
**/
class GenesServerPolicy {
	static inline final MARK = ":genes.generate";

	/** Call once for each compile, in an initialization macro. **/
	public static function requireFullGeneration():Void {
		Genes.outExtension = ".js";
		// Haxe can call this more than once in one compile; the marks of the
		// current compile come later, from `Context.onGenerate`.
		Context.onAfterTyping(types -> {
			for (type in types) {
				switch type {
					case TClassDecl(_.get().meta => meta) | TEnumDecl(_.get().meta => meta) | TTypeDecl(_.get().meta => meta):
						meta.remove(MARK);
					case TAbstract(_):
				}
			}
		});
	}
}
#end

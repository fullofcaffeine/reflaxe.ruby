package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyNaming;

/**
	Nests the declaration of one Haxe type in the Ruby modules of its package.

	`haxe.ds.StringMap` is declared as `module Haxe; module Ds; class StringMap`.
	Nested bodies, not the compact `Haxe::Ds::StringMap` form, are what let a
	generated reference resolve in the enclosing modules before `Object`; the
	opt-in namespace root (`RubyNamespaceRoot`) depends on that.

	A package part is a `module`, with two exceptions. `sys` is the `Sys`
	class. A part with a leading underscore is the private implementation
	package that Haxe names after its owner (`haxe.ds._List.ListIterator`,
	`_Any.Any_Impl_`); Ruby must reopen the owner with its own keyword, so a
	class owner is reopened with `class`. `ownerIsModule` answers for the
	metadata that turns a Haxe class into a Ruby module, which `RubyCompiler`
	owns.
**/
class RubyModuleNesting {
	/**
		Returns `statement` nested in the modules of `pack`. Pure Ruby output
		also nests the result below the namespace root; Rails output passes
		`rooted` false.
	**/
	public static function wrap(pack:Array<String>, statement:RubyStatement, ownerIsModule:ClassType->Bool, rooted:Bool):RubyStatement {
		var wrapped = statement;
		var i = pack == null ? -1 : pack.length - 1;
		while (i >= 0) {
			var constant = RubyNaming.toConstantName(pack[i]);
			wrapped = i == 0
				&& pack[i] == "sys" ? RubyClassDecl(constant,
					[wrapped]) : isPrivateImplementationPart(pack[i])
				&& ownerIsClass(pack, i, ownerIsModule) ? RubyClassDecl(constant, [wrapped]) : RubyModuleDecl(constant, [wrapped]);
			i -= 1;
		}
		return rooted ? RubyNamespaceRoot.wrap(wrapped) : wrapped;
	}

	static function isPrivateImplementationPart(part:String):Bool {
		return part != null && part.length > 1 && part.charAt(0) == "_";
	}

	// Abstracts, enums and interfaces are Ruby modules; so is Haxe `Math` (`HxMath`).
	static function ownerIsClass(pack:Array<String>, index:Int, ownerIsModule:ClassType->Bool):Bool {
		var ownerPack = pack.slice(0, index);
		ownerPack.push(pack[index].substr(1));
		try {
			return switch (Context.getType(ownerPack.join("."))) {
				case TInst(t, _): var classType = t.get(); !classType.isInterface && !ownerIsModule(classType) && !(classType.pack.length == 0
						&& classType.name == "Math");
				case _:
					false;
			}
		} catch (_:haxe.Exception) {
			return false;
		}
	}
}
#end

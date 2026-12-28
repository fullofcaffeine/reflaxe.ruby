package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyNaming;

/**
	An inline sys method taken as a value has to keep the same identity at
	every read. Compile its typed body once, in its own local scope. Storing
	the lambda on a module avoids capturing any caller or caching across apps.
**/
class RubySysCallbacks {
	static function constant(name:String):String {
		return RubyNaming.toMethodName(name).toUpperCase();
	}

	public static function declarations(owner:ClassType, lower:TypedExpr->RubyExpr):Array<RubyStatement> {
		var body:Array<RubyStatement> = [];
		for (field in owner.statics.get()) {
			if (!RubyRuntimeReferences.isNamedByCode(owner, field.name))
				continue;
			var expr = field.expr();
			if (!field.kind.match(FMethod(MethInline)) || expr == null || !expr.expr.match(TFunction(_)))
				Context.error('Expected an inline body for ${owner.module}.${field.name}.', field.pos);
			body.push(RubyAssign(RubyConstantPath(constant(field.name)), lower(expr)));
		}
		return body;
	}

	public static function reference(owner:ClassType, path:String, field:ClassField, pos:Position):RubyExpr {
		// A generated reference outside the indexed bodies must never name a missing constant.
		if (!RubyRuntimeReferences.isNamedByCode(owner, field.name))
			Context.error('No runtime callback was generated for ${owner.module}.${field.name}.', pos);
		return RubyConstantPath(path + "::" + constant(field.name));
	}
}
#end

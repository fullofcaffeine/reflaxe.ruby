package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;

/**
	Finds a local declaration without a value that Ruby does not need.

	Haxe declares some locals first and assigns them later: `var a; a = x;`.
	Haxe's inline-constructor pass does this when it splits a local object
	literal into one local per field, so a mailer that builds a locals object
	gets `locals_name = nil` followed by `locals_name = name`. A Ruby local
	comes into existence at its first assignment, so the `= nil` line is
	needed only when something reads the local, or assigns it in a nested
	block, before that first plain assignment.

	`isOverwrittenBeforeUse` proves the safe case on the typed AST: the
	declaration has no value (or `null`), and the first later statement of the
	same block that mentions the local at all is a plain `local = value` whose
	value does not read it. Nothing can observe the `nil`: no statement in
	between names the local, and the assignment is in the same Ruby scope.
	Any other shape keeps the declaration. The module is pure and has no
	dependency on `RubyCompiler`.
**/
class RubyLocalDeclarations {
	/** The local that `statements[index]` declares when the declaration can be left out, or `null`. **/
	public static function overwrittenBeforeUse(statements:Array<TypedExpr>, index:Int):Null<TVar> {
		var local = switch (statements[index].expr) {
			case TVar(variable, init) if (init == null || isNull(init)): variable;
			case _: return null;
		}
		for (later in index + 1...statements.length) {
			switch (unwrapStatement(statements[later]).expr) {
				case TBinop(OpAssign, {expr: TLocal(target)}, value) if (target.id == local.id):
					return mentions(value, local) ? null : local;
				case _:
					if (mentions(statements[later], local)) {
						return null;
					}
			}
		}
		return null;
	}

	static function isNull(expr:TypedExpr):Bool {
		return unwrapStatement(expr).expr.match(TConst(TNull));
	}

	/** The wrappers that statement lowering also looks through. **/
	static function unwrapStatement(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, null): unwrapStatement(inner);
			case _: expr;
		}
	}

	/** Whether `expr` names `local` anywhere, nested functions included. **/
	static function mentions(expr:TypedExpr, local:TVar):Bool {
		return switch (expr.expr) {
			case TLocal(found): found.id == local.id;
			case TVar(declared, _) if (declared.id == local.id): true;
			case _:
				var found = false;
				TypedExprTools.iter(expr, child -> if (!found && mentions(child, local)) found = true);
				found;
		}
	}
}
#end

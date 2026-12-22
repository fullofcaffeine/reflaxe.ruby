package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import reflaxe.helpers.ClassFieldHelper;

/**
	The typed code of a class field, for a pass that reads the whole program.

	Why: `ClassField.expr()` makes the macro interpreter encode the whole typed
	tree again for each call. Reflaxe encodes the body of each method that it
	compiles once and keeps it for the rest of the build, in the data that
	`ClassFieldHelper.findFuncData` returns. The passes that also need those
	bodies (runtime constants, require lines, view locals) take them from
	there, so a body is encoded once and not once for each pass.

	Contract:

	- Call this only after typing, inside Reflaxe's compile window. Macros that
	  run while the program is typed must call `field.expr()`, because a body
	  can still change.
	- `owner` is the class that declares `field`.
	- The trees are shared. Do not change them.
	- Nothing outlives the build: Haxe initializes the macro statics of Reflaxe
	  again for each compile of a server.

	A variable is not kept: its initial value is read again for each call.
**/
class RubyFieldBodies {
	/** The function of a method of `owner`, or null for a variable and for a method without a body. **/
	public static function functionOf(owner:ClassType, field:ClassField, isStatic:Bool):Null<TFunc> {
		return switch (field.kind) {
			case FMethod(_): ClassFieldHelper.findFuncData(field, owner, isStatic)?.tfunc;
			case FVar(_, _): null;
		}
	}

	/** The body of a method or the initial value of a variable, or null when `field` has no code. **/
	public static function codeOf(owner:ClassType, field:ClassField, isStatic:Bool):Null<TypedExpr> {
		return field.kind.match(FMethod(_)) ? functionOf(owner, field, isStatic)?.expr : field.expr();
	}

	/** Calls `visit` with the owner's code: static fields, instance fields, then the constructor. **/
	public static function each(owner:ClassType, visit:TypedExpr->Void):Void {
		function visitField(field:ClassField, isStatic:Bool):Void {
			var code = codeOf(owner, field, isStatic);
			if (code != null) {
				visit(code);
			}
		}
		for (field in owner.statics.get()) {
			visitField(field, true);
		}
		for (field in owner.fields.get()) {
			visitField(field, false);
		}
		if (owner.constructor != null) {
			visitField(owner.constructor.get(), false);
		}
	}
}
#end

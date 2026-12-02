package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;

/**
	Finds the classes that a static variable initializer constructs.

	Ruby runs a static initializer while the class body loads. `run.rb` loads the
	generated files in name order, so `static var r = new Helper()` in a file
	that sorts before `helper.rb` raised `NameError` at load
	(`haxe.Unserializer.DEFAULT_RESOLVER` was the first case). `RubyCompiler`
	turns each type returned here into a `require_relative` at the top of the
	file, as it does for a superclass.

	The typed expression is used because a module-private class, such as
	`haxe._Unserializer.DefaultResolver`, has no path that the untyped
	initializer scan can resolve. A function body is skipped: it does not run at
	load time.
**/
class RubyStaticInitializerRequires {
	public static function constructedTypes(initializer:Null<TypedExpr>):Array<Type> {
		var found:Array<Type> = [];
		function scan(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TFunction(_):
					return;
				case TNew(classRef, params, _):
					found.push(TInst(classRef, params));
				case _:
			}
			TypedExprTools.iter(expr, scan);
		}
		if (initializer != null) {
			scan(initializer);
		}
		return found;
	}
}
#end

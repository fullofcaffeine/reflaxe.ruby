package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;

/**
	Names the ActiveRecord class method behind a typed model factory stub.

	`ModelMacro` generates `Model.create`, `Model.createBang` and `Model.build`.
	Rails spells them `create`, `create!` and `new`. `RubyCompiler` owns the
	call shape; this service owns only the name decision, including the case
	where the attributes are not an object literal (for example the permitted
	params from `ParamsMacro.requirePermit`). There the generic call path
	would keep the Haxe name and emit `Todo.build(attrs)`, which is not an
	ActiveRecord class method and fails at run time.
**/
class RailsActiveRecordFactoryCall {
	/** Ruby method name for the Haxe stub name `create`, `createBang` or `build`. **/
	public static function methodName(haxeName:String):String {
		return switch (haxeName) {
			case "createBang": "create!";
			case "build": "new";
			case _: "create";
		}
	}

	/**
		True when a call with non-literal attributes needs the Ruby name.

		`create` keeps the generic path because its Haxe and Ruby names are the
		same. The rename applies only to a direct `@:railsModel` class
		reference, so an unrelated `build` method on another class is not
		rewritten.
	**/
	public static function needsRename(rubyName:String, target:TypedExpr):Bool {
		return rubyName != "create" && isModelClassExpr(target);
	}

	static function isModelClassExpr(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TTypeExpr(TClassDecl(classRef)): classRef.get().meta.has(":railsModel");
			case TMeta(_, inner) | TParenthesis(inner): isModelClassExpr(inner);
			case _: false;
		}
	}
}
#end

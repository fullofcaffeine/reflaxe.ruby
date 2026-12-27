package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/**
	Reads the Rails name of a typed `rails.action_controller.SessionKey<T>`, `FlashKey` or `CookieKey`.

	The `SessionKey` factory macros check the name and expand to the string
	literal under an identity cast. A key therefore reaches the compiler as
	that literal (a `static inline final` key, which Haxe copies to each use,
	or a factory call written at the use), or as a read of the `final` field
	that holds it. In both cases the controller store lowering emits the Rails
	symbol, `session[:user_id]`, with the name exactly as the app wrote it:
	unlike the deprecated `String` keys, a typed key is not converted to
	snake_case, because the factory accepts only names that are already Rails
	names.

	Any other key expression (a parameter, a local, a `var` field that code
	may reassign) has no name the compiler can prove. `railsName` returns null
	for it, and the store lowering passes the runtime value, the name as a Ruby
	`String`, which Rails reads the same way because session keys are strings.
**/
class RailsSessionKeys {
	/** True when `type` is `SessionKey<T>`, `FlashKey` or `CookieKey`, through typedefs and monomorphs. **/
	public static function isTypedKey(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => abstractType, _): ["SessionKey", "FlashKey", "CookieKey"].contains(abstractType.name) && abstractType.pack.join(".") == "rails.action_controller";
			case _:
				false;
		}
	}

	/**
		The checked Rails name of a typed key, or null when `expr` is not one or
		its name is not visible at compile time. A `FlashKey` or `CookieKey` also reaches a
		`String` parameter of its store, under a cast that keeps its type.
	**/
	public static function railsName(expr:TypedExpr):Null<String> {
		return isTypedKey(expr.t) || isTypedKey(unwrapTypedExpr(expr).t) ? literalName(expr) : null;
	}

	static function literalName(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(name)):
				name;
			case TField(_, FStatic(_, fieldRef)):
				// Only a `final` field: a `static var` key may be reassigned at runtime.
				var field = fieldRef.get();
				var initializer = field.isFinal ? field.expr() : null;
				initializer == null ? null : literalName(initializer);
			case _:
				null;
		}
	}
}
#end

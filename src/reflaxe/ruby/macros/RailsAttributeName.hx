package reflaxe.ruby.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.macros.UserCode;

/**
	The typed attribute name of an HHX tag: `<div ${TodoHooks.flashAttr} hidden>`.

	The name becomes plain text while `RailsInlineMarkup` parses the tag, before
	any rule reads it. From there on the tag is the same as one with the name
	written out, so every rule for a literal name also holds for a typed one:
	the arguments of helper tags, event handlers, URL and style attributes.

	Only a constant that Haxe knows at compile time is accepted. The constant
	needs its class name: the parser does not know the parameters and local
	variables of the view method, and one of them could have the same name as an
	imported constant.
**/
class RailsAttributeName {
	static inline final EXAMPLE = "for example `<div ${TodoHooks.flashAttr}>` with `static inline final flashAttr = \"data-flash\"` in TodoHooks";

	/** The attribute name that `expr` stands for. Stops the compile when it is not one. **/
	public static function resolve(expr:Expr):String {
		var name = switch (expr.expr) {
			case EField(_, _): constant(expr);
			case _: null;
		}
		if (name == null) {
			return reject("must be a String constant of a class, "
				+ EXAMPLE
				+ ". For a value that changes, write the name and splice the value: `name=${...}`.", expr);
		}
		if (!~/^[A-Za-z0-9_:.-]+$/.match(name)) {
			return reject('is "$name", which is not an attribute name in HHX. Use letters, digits, `-`, `_`, `:` and `.` only.', expr);
		}
		return name;
	}

	static function reject(problem:String, expr:Expr):String {
		return UserCode.fail(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ATTRIBUTE_NAME_NOT_CONSTANT) + "The attribute name in ${...} " + problem, expr.pos);
	}

	static function constant(expr:Expr):Null<String> {
		var own = ownField(expr);
		if (own != null) {
			return ownConstant(own);
		}
		// A view method parameter, such as `locals`, is not known here. Haxe says
		// "Unknown identifier" for it, which would hide the rule. Any other error,
		// such as a misspelled constant, is the one to show.
		var typed = try Context.typeExpr(expr) catch (error:haxe.macro.Expr.Error) {
			if (~/^Unknown identifier : [a-z_]/.match(error.message)) {
				return null;
			}
			throw error;
		}
		return typedConstant(typed);
	}

	/** The field when `expr` names a member of the class that is being built. Haxe cannot type that class yet. **/
	static function ownField(expr:Expr):Null<Field> {
		var local = Context.getLocalClass();
		return switch (expr.expr) {
			case EField({expr: EConst(CIdent(owner))}, name) if (local != null && local.get().name == owner):
				Lambda.find(Context.getBuildFields(), field -> field.name == name);
			case _: null;
		}
	}

	static function ownConstant(field:Field):Null<String> {
		var access = field.access ?? [];
		if (!access.contains(AStatic) || !(access.contains(AInline) || access.contains(AFinal))) {
			return null;
		}
		return switch (field.kind) {
			case FVar(_, {expr: EConst(CString(value, DoubleQuotes))}): value;
			case FVar(_, value) if (value != null && value.expr.match(EField(_, _))): constant(value);
			case _: null;
		}
	}

	static function typedConstant(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TConst(TString(value)): value;
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): typedConstant(inner);
			case TField(_, FStatic(_, _.get() => field)) if (field.isFinal):
				var value = UserCode.body(field);
				value == null ? null : typedConstant(value);
			case _: null;
		}
	}
}
#end

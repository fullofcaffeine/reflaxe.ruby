package reflaxe.macros;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import haxe.macro.ExprTools;
import haxe.macro.MacroStringTools;
import haxe.macro.Type;
#end

/**
	Types code of the user inside an expression macro, and leaves its errors to
	the ordinary compile.

	Why: `Context.typeExpr` and `Context.typeof` stop at the first message of an
	error. A wrong column in `where` has several: the first one is only "Could
	not find a suitable overload", and the field name comes after it. The same
	happens in a method that the expression calls, because Haxe types the body
	of a method when something first asks for its type. A macro that catches the
	error and prints a message of its own hides the cause completely.

	How to use it: the macro does its work in `expand`, types with `typeExpr` or
	`typeof`, and reports a refused expression with `reject`. When an expression
	has an error of its own, `expand` returns code that contains the expression
	as the user wrote it. Haxe then types it in the ordinary way, with all
	messages at their ordinary positions.

	A build macro has no expression to return, so it can only use `body` and
	`fail`.
**/
class UserCode {
	#if macro
	/** Runs the work of an expression macro. See the class comment. **/
	public static function expand(build:Void->Expr):Expr {
		return try {
			build();
		} catch (error:UserCodeError) {
			var expr = error.expr;
			macro @:pos(expr.pos) {
				var checked = $expr;
				reflaxe.macros.UserCode.explain($expr, $v{error.message});
			}
		}
	}

	/** `Context.typeExpr` for code of the user. Call it inside `expand`, or catch `UserCodeError`. **/
	public static function typeExpr(expr:Expr):TypedExpr {
		settle(expr);
		return try Context.typeExpr(expr) catch (error:haxe.macro.Expr.Error) throw new UserCodeError(error.message, expr);
	}

	/** `Context.typeof` for code of the user. Call it inside `expand`, or catch `UserCodeError`. **/
	public static function typeof(expr:Expr):Type {
		settle(expr);
		return try Context.typeof(expr) catch (error:haxe.macro.Expr.Error) throw new UserCodeError(error.message, expr);
	}

	/**
		Reports that the macro does not accept `expr`. An error of the expression
		itself is the cause, so it is reported instead of `message`. Call it
		inside `expand`.
	**/
	public static function reject(message:String, expr:Expr):Void {
		typeExpr(expr);
		Context.error(message, expr.pos);
	}

	/**
		Stops a build macro with an error. Use it in place of `Context.error`
		there: after that call Haxe adds a second error, "Build failure", at the
		`@:build` metadata, which is a file that the user did not write. Haxe does
		not add it to an error that the macro throws.
	**/
	public static function fail<T>(message:String, pos:Position):T {
		throw new haxe.macro.Expr.Error(message, pos);
	}

	/**
		The typed initializer or function of a field, or null. `ClassField.expr()`
		alone types a body that Haxe did not reach yet, with the fault that the
		class comment describes.
	**/
	public static function body(field:ClassField):Null<TypedExpr> {
		Context.follow(field.type);
		return field.expr();
	}

	/** True when `expr` uses the identifier `name`. A macro asks this before it declares a variable around code of the user. **/
	public static function mentions(expr:Expr, name:String):Bool {
		var found = expr.expr.match(EConst(CIdent(_ == name => true)));
		ExprTools.iter(expr, part -> found = found || mentions(part, name));
		return found;
	}

	/**
		Types the bodies that Haxe needs for the type of `expr`, as the ordinary
		compile does: `Context.follow` resolves the type of a field without the
		error handling of `Context.typeof`. Haxe would type the same bodies during
		`Context.typeof`, and the error of one of them would end the compile.

		It reads only what Haxe can type on its own. It does not enter a function
		or a block, whose local variables exist only there, or the arguments of
		another macro. It does not know static extensions.
	**/
	static function settle(expr:Expr):Void {
		switch (expr.expr) {
			case EConst(CIdent(_)) | EField(_, _):
				settleReference(expr);
			case EConst(CString(text, SingleQuotes)) if (text.indexOf("$") >= 0):
				settle(MacroStringTools.formatString(text, expr.pos));
			case ECall(callee, args):
				var takesValues = switch (callee.expr) {
					case EConst(CIdent(_)) | EField(_, _):
						settleReference(callee);
					case _:
						settle(callee);
						true;
				}
				if (takesValues) {
					for (arg in args) {
						settle(arg);
					}
				}
			case ENew(path, args):
				for (arg in args) {
					settle(arg);
				}
				switch (try Context.follow(Context.resolveType(TPath(path), expr.pos)) catch (_:haxe.macro.Expr.Error) null) {
					case TInst(_.get().constructor => constructor, _) if (constructor != null):
						Context.follow(constructor.get().type);
					case _:
				}
			case EArray(_, _) | EParenthesis(_) | EBinop(_, _, _) | EUnop(_, _, _) | EObjectDecl(_) | EArrayDecl(_) | ETernary(_, _, _) | EIf(_, _, _) |
				ECheckType(_, _) | ECast(_, _) | EMeta(_, _):
				ExprTools.iter(expr, settle);
			case _:
		}
	}

	/** Types the member that an identifier or a field access names. True when it was found and is not a macro. **/
	static function settleReference(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CIdent(name)): var local = Context.getLocalClass(); Context.getLocalTVars()
					.exists(name) || (local != null && settleMember(local.get(), name));
			case EField(owner, name):
				settle(owner);
				switch (typeOrNull(owner)) {
					case null:
						false;
					case TAnonymous(_.get().status => AEnumStatics(_)):
						true;
					case TInst(_.get() => type, _):
						settleMember(type, name);
					case TAnonymous(_.get().status => AClassStatics(_.get() => type)):
						settleField(type.statics.get(), name);
					case TAbstract(_.get().impl => impl, _) | TAnonymous(_.get().status => AAbstractStatics(_.get().impl => impl)) if (impl != null):
						settleField(impl.get().statics.get(), name);
					case _:
						false;
				}
			case _:
				false;
		}
	}

	static function settleMember(type:ClassType, name:String):Bool {
		var current = type;
		while (current != null) {
			if (settleField(current.fields.get(), name)) {
				return true;
			}
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return settleField(type.statics.get(), name);
	}

	static function settleField(fields:Array<ClassField>, name:String):Bool {
		for (field in fields) {
			if (field.name == name) {
				Context.follow(field.type);
				return !field.kind.match(FMethod(MethMacro));
			}
		}
		return false;
	}

	static function typeOrNull(expr:Expr):Null<Type> {
		return try Context.follow(Context.typeof(expr)) catch (_:haxe.macro.Expr.Error) null;
	}
	#end

	/**
		Only for the code of `expand`. Haxe has typed `expr` just before this
		macro runs, and has reported its error. When there was none, the macro
		that refused the expression reports `message`.
	**/
	public static macro function explain(expr:Expr, message:String):Expr {
		var valid = try {
			Context.typeExpr(expr);
			true;
		} catch (_:haxe.macro.Expr.Error) {
			false;
		}
		if (valid) {
			Context.error(message, expr.pos);
		}
		return macro null;
	}
}

#if macro
/** The error of an expression of the user, which `UserCode.expand` gives back to Haxe. **/
class UserCodeError extends haxe.Exception {
	public final expr:Expr;

	public function new(message:String, expr:Expr) {
		super(message);
		this.expr = expr;
	}
}
#end

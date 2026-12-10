package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/**
	Finds the value inside the block that an inline abstract conversion leaves
	in the typed AST.

	An abstract such as `Status`, `MailAddress`, or `RenderLocals` converts a
	value through an inline constructor (`inline function new(v) this = v;`).
	Inlining leaves a block that only copies the value into a box and returns
	the box:

	```haxe
	{ var this1; this1 = value; this1; }                     // argument used directly
	{ var v = value; var this1; this1 = v; this1; }          // argument bound first
	{ var v = value; { var this1; this1 = cast v; cast this1; }; }  // through an @:from
	{ var this1 = value; this1; }                            // through an inline @:to
	```

	The typer binds the argument to a local when it is not a constant or a
	local (an object or array literal, a call), and adds casts where the box
	type differs. Each shape evaluates `value` once and returns it, so the
	compiler may emit `value` alone: a keyword argument stays a Ruby literal and
	a Rails locals object keeps its symbol keys. Every block in value position
	gets the same treatment, so an argument such as `Routes.filePath("a")`
	prints as `file_path("a")`, not as a `begin this1 = nil ... end` block.

	`value` recognizes only these exact shapes: the bound local and the box
	must not be read anywhere else, and the box must start as nothing or
	`null`. Any other block is not an identity and returns `null`. The module
	is pure and has no dependency on `RubyCompiler`.

	The box of the first shape exists before `value` runs, so `value` must not
	read it. A recursive local function has the same outline and does read
	it: Haxe types `function fact(n) ... fact(n - 1) ...; fact` as
	`{ var fact = null; fact = function(n) ... fact(n - 1) ...; fact; }`.
	Returning the function alone would leave its call to `fact` unbound.
**/
class RubyIdentityCarrier {
	/** The carried value, or `null` when `expr` is not an identity block. **/
	public static function value(expr:TypedExpr):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TBlock([
				{expr: TVar(valueLocal, valueInit)},
				{expr: TVar(boxLocal, boxInit)},
				{expr: TBinop(OpAssign, {expr: TLocal(assignLocal)}, source)},
				ret
			]) if (valueInit != null && isEmptyBox(boxInit) && boxLocal.id == assignLocal.id && sameLocal(ret, boxLocal) && sameLocal(source, valueLocal)):
				valueInit;
			case TBlock([
				{expr: TVar(boxLocal, boxInit)},
				{expr: TBinop(OpAssign, {expr: TLocal(assignLocal)}, source)},
				ret
			]) if (isEmptyBox(boxInit) && boxLocal.id == assignLocal.id && sameLocal(ret, boxLocal) && !readsLocal(source, boxLocal)):
				source;
			case TBlock(_) if (boundValue(expr) != null):
				boundValue(expr);
			case TBlock([{expr: TVar(valueLocal, valueInit)}, inner]) if (valueInit != null):
				carriesLocal(inner, valueLocal) ? valueInit : null;
			case _:
				null;
		}
	}

	/**
		The value of `{ var v = value; v; }`, the block an inline `@:to`
		conversion leaves when its receiver is not a local, or `null`.

		Binding a fresh local and returning it is `value` evaluated once. A
		local named function is the exception, because its body can call itself
		through the local, so it keeps its block.
	**/
	public static function boundValue(expr:TypedExpr):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TBlock([{expr: TVar(valueLocal, valueInit)}, ret]) if (valueInit != null && sameLocal(ret, valueLocal) && !isFunction(valueInit)):
				valueInit;
			case _:
				null;
		}
	}

	static function isFunction(expr:TypedExpr):Bool {
		return unwrapTypedExpr(expr).expr.match(TFunction(_));
	}

	/** Whether `inner` is an identity block that carries exactly `local`. **/
	static function carriesLocal(inner:TypedExpr, local:TVar):Bool {
		var carried = value(inner);
		return carried != null && sameLocal(carried, local);
	}

	static function isEmptyBox(init:Null<TypedExpr>):Bool {
		return init == null || unwrapTypedExpr(init).expr.match(TConst(TNull));
	}

	/** Whether `expr` reads `local` anywhere, including inside a nested function. **/
	static function readsLocal(expr:TypedExpr, local:TVar):Bool {
		return switch (expr.expr) {
			case TLocal(read): read.id == local.id;
			case _:
				var found = false;
				TypedExprTools.iter(expr, child -> if (!found && readsLocal(child, local)) found = true);
				found;
		}
	}

	static function sameLocal(expr:TypedExpr, local:TVar):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TLocal(found): found.id == local.id;
			case _: false;
		}
	}
}
#end

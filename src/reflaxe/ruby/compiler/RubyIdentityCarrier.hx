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

	A constructor that computes its value (`this = v + v`) or runs code before
	it sets `this`, and an inline operator that returns a new abstract value,
	leave the same box at the end of a longer block:
	`{ var v = value; var this1; this1 = v + v; this1; }`. `unboxedTail`
	removes that box. `statements` applies both rules to the statements of a
	block, for the lowerings of a block that do not go through `value`: a
	statement whose value nothing uses (`Status.named(name);`), and a `switch`
	arm, `if` branch, or `try` body. `RubyValueTailLowering` finds the tail of
	a block through the same function, so the tail it keeps in value form is
	the tail that is lowered.
**/
class RubyIdentityCarrier {
	/** The carried value, or `null` when `expr` is not an identity block. **/
	public static function value(expr:TypedExpr):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TBlock(exprs): carried(exprs);
			case _: null;
		}
	}

	/**
		The statements to lower for a block with statements `exprs`: the
		carried value alone for an identity block with a box, else `exprs`
		without a trailing box (see `unboxedTail`).

		A block that only binds a local and reads it (`{ var v = value; v; }`)
		keeps its statements here, also as the inner block of the nested
		shape. In a `switch` arm such a block is the pattern variable of
		`case Leaf(v): v`, and the arm keeps that name.
	**/
	public static function statements(exprs:Array<TypedExpr>):Array<TypedExpr> {
		var value = carried(exprs, false);
		return value != null ? [value] : unboxedTail(exprs);
	}

	/**
		`exprs` with a trailing abstract box replaced by the value put in it:
		`[..., var this1; ...; this1 = value; this1]` gives `[..., ..., value]`.

		The box is the `this` of an inlined abstract constructor, so it has
		Haxe's name for an abstract `this` (`this1`, `this2`, ...). It starts as
		nothing or `null`, no statement between its declaration and the
		assignment reads or writes it, and `value` does not read it. The block
		still evaluates the same statements in the same order, `value` once,
		and gives the same value. Any other list comes back unchanged.

		When the box held the constructor's argument and the statement just
		before it binds that argument (`[..., var v = arg; var this1; this1 =
		v; this1]`), the result ends in `arg`, as `value` gives for the same
		block without the earlier statements.
	**/
	public static function unboxedTail(exprs:Array<TypedExpr>):Array<TypedExpr> {
		var count = exprs.length;
		if (count < 3) {
			return exprs;
		}
		var box:Null<TVar> = null;
		var source:Null<TypedExpr> = null;
		switch (exprs[count - 2].expr) {
			case TBinop(OpAssign, {expr: TLocal(assigned)}, value)
				if (isAbstractThis(assigned) && sameLocal(exprs[count - 1], assigned) && !readsLocal(value, assigned)):
				box = assigned;
				source = value;
			case _:
				return exprs;
		}
		var index = count - 3;
		while (index >= 0) {
			switch (exprs[index].expr) {
				case TVar(declared, init) if (declared.id == box.id):
					return isEmptyBox(init) ? withTail(exprs.slice(0, index).concat(exprs.slice(index + 1, count - 2)), source) : exprs;
				case _ if (readsLocal(exprs[index], box)):
					return exprs;
				case _:
			}
			index--;
		}
		return exprs;
	}

	/** `kept` followed by `source`, where a `source` local that the last statement of `kept` binds becomes that statement's value. **/
	static function withTail(kept:Array<TypedExpr>, source:TypedExpr):Array<TypedExpr> {
		var last = kept.length - 1;
		return switch (last >= 0 ? kept[last].expr : null) {
			case TVar(bound, init) if (init != null && sameLocal(source, bound) && !isFunction(init)):
				kept.slice(0, last).concat([init]);
			case _:
				kept.concat([source]);
		}
	}

	/**
		The value an identity block with statements `exprs` carries, or `null`.
		`bound` also accepts a block that only binds a local and reads it
		(`{ var v = value; v; }`), at the top or as the inner block of the
		nested shape.
	**/
	static function carried(exprs:Array<TypedExpr>, bound = true):Null<TypedExpr> {
		return switch (exprs) {
			case [
				{expr: TVar(valueLocal, valueInit)},
				{expr: TVar(boxLocal, boxInit)},
				{expr: TBinop(OpAssign, {expr: TLocal(assignLocal)}, source)},
				ret
			] if (valueInit != null && isEmptyBox(boxInit) && boxLocal.id == assignLocal.id && sameLocal(ret, boxLocal) && sameLocal(source, valueLocal)):
				valueInit;
			case [
				{expr: TVar(boxLocal, boxInit)},
				{expr: TBinop(OpAssign, {expr: TLocal(assignLocal)}, source)},
				ret
			] if (isEmptyBox(boxInit) && boxLocal.id == assignLocal.id && sameLocal(ret, boxLocal) && !readsLocal(source, boxLocal)):
				source;
			// `{ var v = value; v; }`, which an inline `@:to` conversion leaves when its receiver is not a local. A local named function keeps its
			// block, because its body can call itself through the local.
			case [{expr: TVar(valueLocal, valueInit)}, ret] if (bound && valueInit != null && sameLocal(ret, valueLocal) && !isFunction(valueInit)):
				valueInit;
			case [{expr: TVar(valueLocal, valueInit)}, inner] if (valueInit != null):
				carriesLocal(inner, valueLocal, bound) ? valueInit : null;
			case _:
				null;
		}
	}

	static function isFunction(expr:TypedExpr):Bool {
		return unwrapTypedExpr(expr).expr.match(TFunction(_));
	}

	/** Whether `inner` is an identity block that carries exactly `local`; `bound` as for `carried`. **/
	static function carriesLocal(inner:TypedExpr, local:TVar, bound:Bool):Bool {
		var value = switch (unwrapTypedExpr(inner).expr) {
			case TBlock(exprs): carried(exprs, bound);
			case _: null;
		}
		return value != null && sameLocal(value, local);
	}

	/** Whether `local` has Haxe's name for the `this` of an inlined abstract (`this1`, `this2`, ...). **/
	static function isAbstractThis(local:TVar):Bool {
		return ~/^this[0-9]+$/.match(local.name);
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

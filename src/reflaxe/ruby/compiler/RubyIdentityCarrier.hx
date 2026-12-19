package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.ds.ObjectMap;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/** Where the one read of a local is in the evaluation order of an expression; see `RubyIdentityCarrier.search`. **/
private enum ReadOrder {
	/** The read is the next step. **/
	Reached;

	/** The expression does not read the local, and the value may move past it. **/
	Passed;

	/** The value must stay where it is. **/
	Blocked;
}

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
	has no dependency on `RubyCompiler`.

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

	An inline abstract method binds its receiver to the same kind of box:
	`Sys.environment().get(key)` inlines to `{ var this1 = Sys.environment();
	this1.get(key); }`. `statements` puts the receiver back in place of the
	box's one read when the receiver still runs once and at the same point
	(see `receiverPlaced`), so the Ruby is `Sys.environment().get(key)`. A box
	that the method body reads twice, reads in a loop or a function, or reads
	after other code that the move would reorder stays.

	The statements of a block without such a box are new expressions, and
	`RubyValueTailLowering` knows the tail of a block by its identity, so each
	such result is kept by the statement array of its block until `reset`.
	That cache is the only state of the module.
**/
class RubyIdentityCarrier {
	/** The statements of the blocks whose receiver boxes `statements` removed, by the statement array of the block. **/
	static var placedBlocks = new ObjectMap<Array<TypedExpr>, Array<TypedExpr>>();

	/** Forgets the blocks of the last compilation. **/
	public static function reset():Void {
		placedBlocks = new ObjectMap();
	}

	/**
		The carried value, or `null` when `expr` is not an identity block. A
		block whose receiver box `statements` removes and that is then one
		expression (`{ var this1 = list(); this1.length; }`) carries that
		expression.
	**/
	public static function value(expr:TypedExpr):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TBlock(exprs):
				var value = carried(exprs);
				if (value == null) {
					var lowered = statements(exprs);
					value = lowered.length == 1 && placedBlocks.get(exprs) == lowered ? lowered[0] : null;
				}
				value;
			case _: null;
		}
	}

	/**
		The statements to lower for a block with statements `exprs`: the
		carried value alone for an identity block with a box, else `exprs`
		without a trailing box (see `unboxedTail`) and with each receiver box
		that can go replaced by its receiver (see `withoutReceiverBoxes`). A
		block gives the same expressions each time it is lowered.

		A block that only binds a local and reads it (`{ var v = value; v; }`)
		keeps its statements here, also as the inner block of the nested
		shape. In a `switch` arm such a block is the pattern variable of
		`case Leaf(v): v`, and the arm keeps that name.
	**/
	public static function statements(exprs:Array<TypedExpr>):Array<TypedExpr> {
		var known = placedBlocks.get(exprs);
		if (known != null) {
			return known;
		}
		var value = carried(exprs, false);
		if (value != null) {
			return [value];
		}
		var unboxed = unboxedTail(exprs);
		var result = withoutReceiverBoxes(unboxed);
		if (result != unboxed) {
			placedBlocks.set(exprs, result);
		}
		return result;
	}

	/**
		`exprs` with each receiver box of an inline abstract method replaced by
		its receiver (see `receiverPlaced`), or `exprs` itself when no box can
		go. The boxes are tried from the last one back, so each one sees the
		statements after it as they are lowered.
	**/
	static function withoutReceiverBoxes(exprs:Array<TypedExpr>):Array<TypedExpr> {
		var result = exprs;
		var index = exprs.length - 2;
		while (index >= 0) {
			switch (result[index].expr) {
				case TVar(box, receiver) if (receiver != null && isAbstractThis(box) && placeable(receiver)):
					var rest = receiverPlaced(result.slice(index + 1), box, receiver);
					if (rest != null) {
						result = result.slice(0, index).concat(rest);
					}
				case _:
			}
			index--;
		}
		return result;
	}

	/**
		The statements `rest` that follow `var box = receiver;`, with the one
		read of `box` replaced by `receiver`, or `null` when that would change
		what the block does.

		The receiver may move into the read when the read is the first step
		that the statements evaluate, apart from steps it cannot affect
		(`placed`). An inline method binds each argument that has an effect
		after the receiver, so in `{ var this1 = a(); var n = b(); this1 +
		n; }` the call `b()` runs between the two. Such arguments, the
		statements between the box and the statement that reads it, move into
		their own reads first, from the last one back: `n` gives `this1 +
		b()`, then the receiver gives `a() + b()`, which runs `a()` and then
		`b()` as before. When one of them cannot move, or the receiver still
		cannot after them, the whole block stays as it is.

		An argument that is a postfix step does not move (`placeable`), because
		its statement form `i = g; g = (g + 1)` reads better than the step in
		value position.
	**/
	static function receiverPlaced(rest:Array<TypedExpr>, box:TVar, receiver:TypedExpr):Null<Array<TypedExpr>> {
		var direct = placed(rest, box, receiver);
		if (direct != null) {
			return direct;
		}
		var current = rest;
		var index = firstReader(rest, box) - 1;
		if (index < 0) {
			return null;
		}
		while (index >= 0) {
			var moved = switch (current[index].expr) {
				case TVar(argument, value) if (value != null && placeable(value)):
					placed(current.slice(index + 1), argument, value);
				case _:
					null;
			}
			if (moved == null) {
				return null;
			}
			current = current.slice(0, index).concat(moved);
			index--;
		}
		return placed(current, box, receiver);
	}

	/** The index of the first statement of `exprs` that mentions `local`, or -1. **/
	static function firstReader(exprs:Array<TypedExpr>, local:TVar):Int {
		for (index in 0...exprs.length) {
			if (readsLocal(exprs[index], local)) {
				return index;
			}
		}
		return -1;
	}

	/**
		Whether `value` may replace the local it initializes: a value that
		prints as an expression. A block that is not an identity, a `switch`,
		a `try`, a loop, a function, and a postfix step keep their local.
	**/
	static function placeable(value:TypedExpr):Bool {
		return switch (bare(value).expr) {
			case TBlock(_): RubyIdentityCarrier.value(value) != null;
			case TSwitch(_, _, _) | TTry(_, _) | TWhile(_, _, _) | TFor(_, _, _) | TFunction(_) | TUnop(OpIncrement | OpDecrement, true, _) | TConst(TNull):
				false;
			case _: true;
		}
	}

	/**
		`exprs` with the one read of `local` replaced by `value`, or `null`.

		`local` must be read exactly once, not by a function, and that read
		must be the first step of `exprs` in evaluation order (`search`). Every
		step before it must be one that `value` can move past: when `value`
		only reads a local that no function captures, any step that does not
		write that local; otherwise a step with no effect that reads nothing
		`value` could change (`inert`). Then `value` still runs once, and
		moving it past those steps changes neither what they do nor what it
		gives.
	**/
	static function placed(exprs:Array<TypedExpr>, local:TVar, value:TypedExpr):Null<Array<TypedExpr>> {
		if (local.capture || countReads(exprs, local) != 1) {
			return null;
		}
		var source = switch (bare(value).expr) {
			case TLocal(read) if (!read.capture): read;
			case _: null;
		}
		var movable = source != null ? (step:TypedExpr) -> !writesLocal(step, source) : (step:TypedExpr) -> inert(step, value);
		for (index in 0...exprs.length) {
			switch (search(exprs[index], local, movable)) {
				case Passed:
				case Reached:
					return exprs.slice(0, index).concat([replaced(exprs[index], local, value)]).concat(exprs.slice(index + 1));
				case Blocked:
					return null;
			}
		}
		return null;
	}

	/**
		Where the read of `local` is in `expr`, in the order in which Haxe and
		the Ruby lowering evaluate `expr`: the receiver of a field or call, then
		the arguments from left to right; the left operand, then the right
		one; the condition of an `if`; the statements of a block in order.
		Only the left operand of `&&` and `||` counts, because the right one
		may not run. Any other place, such as a loop, a function, a `switch`,
		an assignment target, or raw Ruby, is `Blocked`.
	**/
	static function search(expr:TypedExpr, local:TVar, movable:TypedExpr->Bool):ReadOrder {
		if (!readsLocal(expr, local)) {
			return movable(expr) ? Passed : Blocked;
		}
		return switch (expr.expr) {
			case TLocal(_):
				Reached;
			case TParenthesis(e) | TMeta(_, e) | TCast(e, null) | TField(e, _) | TUnop(OpNot | OpNeg | OpNegBits, false, e) | TEnumIndex(e) |
				TEnumParameter(e, _, _) | TReturn(e) | TThrow(e) | TVar(_, e) | TIf(e, _, _) | TBinop(OpBoolAnd | OpBoolOr, e, _):
				searchIn([e], local, movable);
			case TBinop(OpAssign, {expr: TLocal(_)}, value):
				searchIn([value], local, movable);
			case TBinop(OpAssign | OpAssignOp(_) | OpNullCoal, _, _):
				Blocked;
			case TBinop(_, e1, e2) | TArray(e1, e2):
				searchIn([e1, e2], local, movable);
			case TCall({expr: TField(target, _)}, args):
				searchIn([target].concat(args), local, movable);
			case TCall({expr: TIdent(_)}, _):
				Blocked;
			case TCall(callee, args):
				searchIn([callee].concat(args), local, movable);
			case TNew(_, _, args) | TArrayDecl(args) | TBlock(args):
				searchIn(args, local, movable);
			case _:
				Blocked;
		}
	}

	/** `search` over `steps` in order: the first step that is not `Passed` decides. **/
	static function searchIn(steps:Array<TypedExpr>, local:TVar, movable:TypedExpr->Bool):ReadOrder {
		for (step in steps) {
			switch (search(step, local, movable)) {
				case Passed:
				case order:
					return order;
			}
		}
		return Blocked;
	}

	/**
		Whether `value`, which may have effects, can run after `step` instead
		of before it: `step` is a constant, a type, an enum value, a read of a
		local that no function captures and `value` does not write, or the
		declaration of a local (which `value` cannot name) with such a value.
	**/
	static function inert(step:TypedExpr, value:TypedExpr):Bool {
		return switch (bare(step).expr) {
			case TConst(_) | TTypeExpr(_) | TField(_, FEnum(_, _)): true;
			case TLocal(read): !read.capture && !writesLocal(value, read);
			case TVar(_, init): init == null || inert(init, value);
			case _: false;
		}
	}

	/** `expr` without parentheses, metadata, and unchecked casts; a checked cast can throw, so it stays. **/
	static function bare(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): bare(inner);
			case _: expr;
		}
	}

	/** `expr` with its one read of `local` replaced by `value`; every subtree without the read keeps its identity. **/
	static function replaced(expr:TypedExpr, local:TVar, value:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TLocal(read) if (read.id == local.id): value;
			case _ if (!readsLocal(expr, local)): expr;
			case _: TypedExprTools.map(expr, child -> replaced(child, local, value));
		}
	}

	/** How many times `exprs` mention `local`, including as an assignment target and inside functions. **/
	static function countReads(exprs:Array<TypedExpr>, local:TVar):Int {
		var count = 0;
		function visit(expr:TypedExpr) {
			switch (expr.expr) {
				case TLocal(read) if (read.id == local.id):
					count++;
				case _:
					TypedExprTools.iter(expr, visit);
			}
		}
		for (expr in exprs) {
			visit(expr);
		}
		return count;
	}

	/** Whether `expr` assigns, steps, or compound-assigns `local` anywhere, including inside a function. **/
	static function writesLocal(expr:TypedExpr, local:TVar):Bool {
		return switch (expr.expr) {
			case TBinop(OpAssign | OpAssignOp(_), target, _) if (sameLocal(target, local)): true;
			case TUnop(OpIncrement | OpDecrement, _, target) if (sameLocal(target, local)): true;
			case _:
				var found = false;
				TypedExprTools.iter(expr, child -> if (!found && writesLocal(child, local)) found = true);
				found;
		}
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

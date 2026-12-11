package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;

/**
	Splits a statement that copies a postfix step of a local into two statements.

	Haxe rewrites `for (i in a...b)` to a `while` whose body starts with
	`var i = g++`, and the inline `keyValueIterator` of an Array declares its
	key first and then assigns it, `key = current++`. A postfix step in value
	position needs the value from before the step, which Ruby can only give
	with a block (`i = (g).tap { g = g + 1 }`), and that block runs on every
	pass of the loop.

	In statement position nothing runs between the copy and the step, so
	`i = g` followed by the ordinary step statement `g = (g + 1)` gives `i` and
	`g` the same values in the same order, including the `haxe.Int32` wrap of
	the step. The split applies only when:

	- the stepped value is a plain local, so reading it again has no effect
	  and cannot raise, and
	- the copy target is a different local, or a new declaration. `g = g++`
	  keeps the old value of `g` in Haxe; two statements would keep the new
	  one, so that shape keeps the block form.

	Every other postfix step, for example one inside a call argument or a loop
	condition, keeps the value form, because a later operand could raise after
	the step and observe it.
**/
class RubyPostfixStepCopy {
	/**
		The step for `var name = local++` or `target = local++` in statement
		position, or `null` when `statement` has another shape. The caller
		lowers `copy(statement)` and then the returned step as two statements.
	**/
	public static function step(statement:TypedExpr):Null<TypedExpr> {
		return switch (statement.expr) {
			case TVar(_, init) if (init != null && counter(init) != null): init;
			case TBinop(OpAssign, {expr: TLocal(target)}, value) if (counter(value) != null && counter(value).id != target.id): value;
			case _: null;
		}
	}

	/** The statement with the plain local read in place of its postfix step. **/
	public static function copy(statement:TypedExpr):TypedExpr {
		return switch (statement.expr) {
			case TVar(declared, init): {expr: TVar(declared, read(init)), pos: statement.pos, t: statement.t};
			case TBinop(OpAssign, target, value): {expr: TBinop(OpAssign, target, read(value)), pos: statement.pos, t: statement.t};
			case _: statement;
		}
	}

	static function read(step:TypedExpr):TypedExpr {
		return switch (step.expr) {
			case TUnop(_, _, local): local;
			case _: step;
		}
	}

	static function counter(value:TypedExpr):Null<haxe.macro.Type.TVar> {
		return switch (value.expr) {
			case TUnop(OpIncrement | OpDecrement, true, {expr: TLocal(local)}): local;
			case _: null;
		}
	}
}
#end

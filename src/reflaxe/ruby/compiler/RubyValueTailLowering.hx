package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/** One typed `switch` arm as Haxe hands it to the compiler. **/
typedef RubyValueTailCase = {values:Array<TypedExpr>, expr:TypedExpr};

/** One typed `catch` arm as Haxe hands it to the compiler. **/
typedef RubyValueTailCatch = {v:TVar, expr:TypedExpr};

/** Lowers one statement body, such as a `switch` arm. **/
typedef RubyValueTailBody = TypedExpr->Array<RubyStatement>;

/** Lowers a `switch`; the last argument lowers each arm. **/
typedef RubyValueTailSwitch = (TypedExpr, Array<RubyValueTailCase>, Null<TypedExpr>, RubyValueTailBody) -> RubyExpr;

/** Lowers a `try`; the last argument lowers the tried body and each `catch` body. **/
typedef RubyValueTailTry = (TypedExpr, Array<RubyValueTailCatch>, RubyValueTailBody) -> RubyExpr;

/**
	The `RubyCompiler` entry points this service needs. They are passed in, so the
	dependency stays one-way.

	- `expr` lowers an expression in value position.
	- `statement` lowers one statement.
	- `body` lowers a statement body whose value is not a postfix step.
	- `switchValue` lowers a `switch` with the given arm lowering.
	- `tryValue` lowers a `try` with the given body lowering.
**/
typedef RubyValueTailLowerer = {
	var expr:TypedExpr->RubyExpr;
	var statement:TypedExpr->RubyStatement;
	var body:RubyValueTailBody;
	var switchValue:RubyValueTailSwitch;
	var tryValue:RubyValueTailTry;
}

/**
	Owns the value of a statement body whose last statement has a statement
	form that yields another value.

	A Ruby body yields its last statement. A used block, a `switch` arm, a
	`try` or `catch` body, or a branch of a statement-shaped `if` inside a used
	block is such a body:

	```haxe
	var s = switch (limit) { case 3: z++; default: z--; };
	var n = { log.push("a"); log.push("b"); };
	```

	This service finds the expressions that give the body its value (the tails)
	through blocks, `if`/`else`, `switch` arms, `try`/`catch`, parentheses,
	metadata, and unchecked casts. The tail of a block is the tail of the
	statements that are lowered: `RubyIdentityCarrier.statements` leaves out
	the box of an inline abstract constructor, so `{ var this1; this1 = z++;
	this1; }` ends in `z++`. Two tails need care:

	- The statement form of a postfix step is `z = (z + 1)`, which yields the
	  new value, while Haxe's `z++` yields the value from before the update.
	  A body that ends in one is lowered here, with the step in value position.
	- The statement form of a special call drops a value that nothing reads:
	  `RubySpecialCalls.discardValue` turns `array.push(x).length` into
	  `array.push(x)`, which yields the Array, not the new length. While a body
	  is lowered, `yieldsValue` reports its tail calls, so they keep their value
	  form; every other statement of the body still drops it.

	A body without such a tail goes back to the caller's ordinary statement
	lowering unchanged, so only the affected shape gets the longer form.
**/
class RubyValueTailLowering {
	/** The tail calls of the bodies being lowered, innermost last; see `yieldsValue`. **/
	static var yieldingCalls:Array<TypedExpr> = [];

	/**
		Clears request-local state after a compilation that stopped on an error,
		and the blocks that `RubyIdentityCarrier` keeps so that this service
		finds the same tails that are lowered.
	**/
	public static function reset():Void {
		yieldingCalls = [];
		RubyIdentityCarrier.reset();
	}

	/** True when the call `expr` gives the body being lowered its value, so its statement form must keep the value form. **/
	public static function yieldsValue(expr:TypedExpr):Bool {
		return yieldingCalls.indexOf(expr) != -1;
	}

	/** Names the compiler entry points once, so call sites pass one value. **/
	public static function lowerer(expr:TypedExpr->RubyExpr, statement:TypedExpr->RubyStatement, body:RubyValueTailBody, switchValue:RubyValueTailSwitch,
			tryValue:RubyValueTailTry):RubyValueTailLowerer {
		return {
			expr: expr,
			statement: statement,
			body: body,
			switchValue: switchValue,
			tryValue: tryValue
		};
	}

	/** Lowers the statements of a used block. `ordinary` lowers a block that needs no change. **/
	public static function block(statements:Array<TypedExpr>, lower:RubyValueTailLowerer,
			ordinary:Array<TypedExpr>->Array<RubyStatement>):Array<RubyStatement> {
		// The statements without an inline abstract's box, as the caller lowers them (RubyIdentityCarrier).
		var exprs = RubyIdentityCarrier.statements(statements);
		if (exprs.length == 0) {
			return ordinary(exprs);
		}
		if (!endsInPostfixStep(exprs[exprs.length - 1])) {
			return keepingValue(exprs[exprs.length - 1], () -> ordinary(exprs));
		}
		// The ordinary path also proves String locals from the statements that
		// follow their declaration. The tail is lowered apart from them here, so
		// the leading statements are lowered one at a time without that proof.
		var leading = [for (index in 0...exprs.length - 1) lower.statement(exprs[index])];
		return RubyPlaceLowering.blockValue(leading, RubyBegin(tail(exprs[exprs.length - 1], lower)));
	}

	/** Lowers one body, such as a `switch` arm, whose value is used. **/
	public static function body(expr:TypedExpr, lower:RubyValueTailLowerer):Array<RubyStatement> {
		return endsInPostfixStep(expr) ? tail(expr, lower) : keepingValue(expr, () -> lower.body(expr));
	}

	/** Lowers a `switch` whose value is used. **/
	public static function switchValue(switchExpr:TypedExpr, cases:Array<RubyValueTailCase>, edef:Null<TypedExpr>, lower:RubyValueTailLowerer):RubyExpr {
		return lower.switchValue(switchExpr, cases, edef, body.bind(_, lower));
	}

	/** Lowers a `try` whose value is used. **/
	public static function tryValue(tryExpr:TypedExpr, catches:Array<RubyValueTailCatch>, lower:RubyValueTailLowerer):RubyExpr {
		return lower.tryValue(tryExpr, catches, body.bind(_, lower));
	}

	/** Lowers `build` while the tail calls of `expr` report `yieldsValue`. **/
	static function keepingValue<T>(expr:TypedExpr, build:Void->T):T {
		var depth = yieldingCalls.length;
		for (tail in tails(expr, [])) {
			if (tail.expr.match(TCall(_, _))) {
				yieldingCalls.push(tail);
			}
		}
		var result = build();
		yieldingCalls.splice(depth, yieldingCalls.length - depth);
		return result;
	}

	/** Reports whether a postfix step gives `expr` its value on some path. **/
	static function endsInPostfixStep(expr:TypedExpr):Bool {
		for (tail in tails(expr, [])) {
			if (tail.expr.match(TUnop(OpIncrement | OpDecrement, true, _))) {
				return true;
			}
		}
		return false;
	}

	/**
		Adds to `out` each expression that gives `expr` its value on some path,
		and returns `out`. An `if` without `else` has no value, and neither has an
		empty block.
	**/
	static function tails(expr:TypedExpr, out:Array<TypedExpr>):Array<TypedExpr> {
		switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				tails(inner, out);
			case TBlock(exprs) if (exprs.length > 0):
				var lowered = RubyIdentityCarrier.statements(exprs);
				tails(lowered[lowered.length - 1], out);
			case TBlock(_) | TIf(_, _, null):
			case TIf(_, eThen, eElse):
				tails(eThen, out);
				tails(eElse, out);
			case TSwitch(_, cases, edef):
				for (branch in cases) {
					tails(branch.expr, out);
				}
				if (edef != null) {
					tails(edef, out);
				}
			case TTry(tryExpr, catches):
				tails(tryExpr, out);
				for (arm in catches) {
					tails(arm.expr, out);
				}
			case _:
				out.push(expr);
		}
		return out;
	}

	static function tail(expr:TypedExpr, lower:RubyValueTailLowerer):Array<RubyStatement> {
		return switch (expr.expr) {
			case TUnop(OpIncrement | OpDecrement, true, _):
				[
					for (statement in RubyPlaceLowering.blockValue([], lower.expr(expr)))
						RubySourceMap.at(expr, statement)
				];
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				body(inner, lower);
			case TBlock(exprs):
				block(exprs, lower, _ -> lower.body(expr));
			case TIf(cond, eThen, eElse) if (eElse != null):
				[
					RubySourceMap.at(expr, RubyIfStmt(lower.expr(cond), body(eThen, lower), body(eElse, lower)))
				];
			case TSwitch(switchExpr, cases, edef):
				[
					RubySourceMap.at(expr, RubyExprStatement(switchValue(switchExpr, cases, edef, lower)))
				];
			case TTry(tryExpr, catches):
				[RubySourceMap.at(expr, RubyExprStatement(tryValue(tryExpr, catches, lower)))];
			case _:
				lower.body(expr);
		}
	}
}
#end

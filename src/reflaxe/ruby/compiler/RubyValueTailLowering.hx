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
	Owns the value of a statement body that ends in `place++` or `place--`.

	A Ruby body yields its last statement. The statement form of a postfix step
	is `z = (z + 1)`, which yields the new value, while Haxe's `z++` yields the
	value from before the update. A used block, a `switch` arm, a `try` or
	`catch` body, or a branch of a statement-shaped `if` inside a used block is
	such a body:

	```haxe
	var s = switch (limit) { case 3: z++; default: z--; };
	```

	This service finds the expression that gives the body its value (the tail)
	through blocks, `if`/`else`, `switch` arms, `try`/`catch`, parentheses, and
	metadata. When the tail is a postfix step it lowers that step in value
	position. A body whose tail is anything else goes back to the caller's
	ordinary statement lowering unchanged, so only the affected shape gets the
	longer form.
**/
class RubyValueTailLowering {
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
	public static function block(exprs:Array<TypedExpr>, lower:RubyValueTailLowerer, ordinary:Array<TypedExpr>->Array<RubyStatement>):Array<RubyStatement> {
		if (exprs.length == 0 || !endsInPostfixStep(exprs[exprs.length - 1])) {
			return ordinary(exprs);
		}
		// The ordinary path also proves String locals from the statements that
		// follow their declaration. The tail is lowered apart from them here, so
		// the leading statements are lowered one at a time without that proof.
		var leading = [for (index in 0...exprs.length - 1) lower.statement(exprs[index])];
		return RubyPlaceLowering.blockValue(leading, RubyBegin(tail(exprs[exprs.length - 1], lower)));
	}

	/** Lowers one body, such as a `switch` arm, whose value is used. **/
	public static function body(expr:TypedExpr, lower:RubyValueTailLowerer):Array<RubyStatement> {
		return endsInPostfixStep(expr) ? tail(expr, lower) : lower.body(expr);
	}

	/** Lowers a `switch` whose value is used. **/
	public static function switchValue(switchExpr:TypedExpr, cases:Array<RubyValueTailCase>, edef:Null<TypedExpr>, lower:RubyValueTailLowerer):RubyExpr {
		return lower.switchValue(switchExpr, cases, edef, body.bind(_, lower));
	}

	/** Lowers a `try` whose value is used. **/
	public static function tryValue(tryExpr:TypedExpr, catches:Array<RubyValueTailCatch>, lower:RubyValueTailLowerer):RubyExpr {
		return lower.tryValue(tryExpr, catches, body.bind(_, lower));
	}

	/** Reports whether a postfix step gives `expr` its value on some path. **/
	static function endsInPostfixStep(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TUnop(OpIncrement | OpDecrement, true, _): true;
			case TParenthesis(inner) | TMeta(_, inner): endsInPostfixStep(inner);
			case TBlock(exprs): exprs.length > 0 && endsInPostfixStep(exprs[exprs.length - 1]);
			case TIf(_, eThen, eElse): eElse != null && (endsInPostfixStep(eThen) || endsInPostfixStep(eElse));
			case TSwitch(_, cases, edef):
				var found = edef != null && endsInPostfixStep(edef);
				for (branch in cases) {
					found = found || endsInPostfixStep(branch.expr);
				}
				found;
			case TTry(tryExpr, catches):
				var found = endsInPostfixStep(tryExpr);
				for (arm in catches) {
					found = found || endsInPostfixStep(arm.expr);
				}
				found;
			case _: false;
		}
	}

	static function tail(expr:TypedExpr, lower:RubyValueTailLowerer):Array<RubyStatement> {
		return switch (expr.expr) {
			case TUnop(OpIncrement | OpDecrement, true, _):
				RubyPlaceLowering.blockValue([], lower.expr(expr));
			case TParenthesis(inner) | TMeta(_, inner):
				body(inner, lower);
			case TBlock(exprs):
				block(exprs, lower, _ -> lower.body(expr));
			case TIf(cond, eThen, eElse) if (eElse != null):
				[RubyIfStmt(lower.expr(cond), body(eThen, lower), body(eElse, lower))];
			case TSwitch(switchExpr, cases, edef):
				[RubyExprStatement(switchValue(switchExpr, cases, edef, lower))];
			case TTry(tryExpr, catches):
				[RubyExprStatement(tryValue(tryExpr, catches, lower))];
			case _:
				lower.body(expr);
		}
	}
}
#end

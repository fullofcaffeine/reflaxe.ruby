package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/**
	Owns the fixed structural Ruby expansion of typed Haxe loops.

	RubyHx deliberately does not retain a loop plan or semantic loop node: the
	backend has one iterator contract, and ordinary assignment, call, and `while`
	syntax preserves every required fact. The caller remains responsible for the
	source-aware decisions—choosing the iterator expression, allocating locals,
	and naming the pass locals that a closure captures—while this owner
	guarantees that the iterable is evaluated exactly once, that the loop
	variable is assigned before each body execution, and that a captured pass
	local is a new Ruby variable in every pass.

	A Ruby `while` has no scope of its own, so a closure made in its body shares
	its locals with every other pass. When the caller reports captured pass
	locals (`RubyBlockSemantics.loopPassCaptures`), the loop becomes a block
	(`0.step do ... end`): a local first assigned in a block is new on each call
	of the block. `break` and `next` keep their loop meaning in that block, and
	`return` still leaves the enclosing method or lambda. `Kernel#loop` is not
	used because it rescues `StopIteration`, which a `while` lets through.
**/
class RubyLoopLowering {
	/**
		Builds a pre-test `while` or, for Haxe `do { } while (cond)`, a post-test
		loop.

		Haxe marks `do`/`while` with `normalWhile == false`. Its body runs once
		before the first test, and `continue` re-evaluates the condition, so it
		needs `RubyDoWhileStmt` (`begin ... end while cond`) and not a plain
		`while` or a `loop do ... break unless cond` block, where `next` would
		skip the test.

		With `passCaptures`, the loop is a block that tests the condition first.
		A post-test loop then skips the test in pass zero only, so `next` still
		reaches the test; `allocateLocal` names that pass counter.
	**/
	public static function compileWhile(cond:RubyExpr, body:Array<RubyStatement>, normalWhile:Bool, ?passCaptures:Array<String>,
			?allocateLocal:String->String):RubyStatement {
		if (passCaptures == null) {
			return normalWhile ? RubyWhileStmt(cond, body) : RubyDoWhileStmt(cond, body);
		}
		if (normalWhile) {
			return blockLoop([], cond, body, passCaptures);
		}
		var pass = allocateLocal("pass");
		return blockLoop([pass], RubyBinary("||", RubyBinary("==", RubyLocal(pass), RubyInt("0")), cond), body, passCaptures);
	}

	/** Builds `iterator = source; while iterator.has_next; value = iterator.next_`. **/
	public static function compileFor(iteratorName:String, variableName:String, iteratorExpr:RubyExpr, body:Array<RubyStatement>,
			?passCaptures:Array<String>):RubyStatement {
		var iterator = RubyLocal(iteratorName);
		var loopBody:Array<RubyStatement> = [RubyAssign(RubyLocal(variableName), RubyCall(iterator, "next_", []))];
		for (statement in body) {
			loopBody.push(statement);
		}
		var hasNext = RubyCall(iterator, "has_next", []);
		return RubyStatementSequence([
			RubyAssign(iterator, iteratorExpr),
			passCaptures == null ? RubyWhileStmt(hasNext, loopBody) : blockLoop([], hasNext, loopBody, passCaptures)
		]);
	}

	/**
		Builds the block form of a loop. The generated comment names the captured
		locals, because `0.step do` in place of `while` is compiler scaffolding
		that a reader of the Ruby file must be able to explain.
	**/
	static function blockLoop(blockArgs:Array<String>, cond:RubyExpr, body:Array<RubyStatement>, passCaptures:Array<String>):RubyStatement {
		var names = [for (name in passCaptures) "`" + name + "`"].join(", ");
		// `while (true)` needs no test line; every other condition is the guard at the top of the block.
		var blockBody:Array<RubyStatement> = cond.match(RubyBool(true)) ? [] : [RubyBreakUnless(cond)];
		for (statement in body) {
			blockBody.push(statement);
		}
		return RubyStatementSequence([
			RubyComment("Block loop, not `while`: a closure captures " + names + ", so each pass needs its own."),
			RubyExprStatement(RubyCallableCall(RubyInt("0"), "step", [], {
				args: blockArgs,
				body: blockBody
			}))
		]);
	}
}

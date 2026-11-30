package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/**
	Owns the fixed structural Ruby expansion of a typed Haxe `for` loop.

	RubyHx deliberately does not retain a loop plan or semantic loop node: the
	backend has one iterator contract, and ordinary assignment, call, and `while`
	syntax preserves every required fact. The caller remains responsible for the
	source-aware decisions—choosing the iterator expression and allocating both
	locals—while this owner guarantees that the iterable is evaluated exactly once
	and that the loop variable is assigned before each body execution.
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
	**/
	public static function compileWhile(cond:RubyExpr, body:Array<RubyStatement>, normalWhile:Bool):RubyStatement {
		return normalWhile ? RubyWhileStmt(cond, body) : RubyDoWhileStmt(cond, body);
	}

	/** Builds `iterator = source; while iterator.has_next; value = iterator.next_`. **/
	public static function compileFor(iteratorName:String, variableName:String, iteratorExpr:RubyExpr, body:Array<RubyStatement>):RubyStatement {
		var iterator = RubyLocal(iteratorName);
		var loopBody:Array<RubyStatement> = [RubyAssign(RubyLocal(variableName), RubyCall(iterator, "next_", []))];
		for (statement in body) {
			loopBody.push(statement);
		}
		return RubyStatementSequence([
			RubyAssign(iterator, iteratorExpr),
			RubyWhileStmt(RubyCall(iterator, "has_next", []), loopBody)
		]);
	}
}

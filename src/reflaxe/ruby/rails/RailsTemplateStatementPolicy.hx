package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/**
	Fail-closed rule for statements inside a `@:railsTemplateAst` body.

	The template printer writes one `HtmlNode` (or one helper value) as ERB.
	It has no place for a statement: a `var`, an assignment, or a call that
	comes before the value in a block would not exist at render time, so a
	later `<%= name %>` raises NameError, or a side effect silently does not
	happen. Every place that reads "the value of a block" therefore goes
	through this service, which reports the statement instead of dropping it:

	- the render method body and `HtmlNode.For` render functions
	  (`returnedMarkup`);
	- a block used as a node, including an `HtmlNode.If` branch (`blockNode`);
	- a view-local helper body (`helperReturn`, reported by
	  `rejectHelperStatement` when the template uses the helper).

	Rejecting was chosen over lowering the statements to `<% ... %>`: a
	template local needs a Ruby name, a scope, and the sink checks of
	`RailsTemplateSinkPolicy`, and none of them covers statements today.
**/
class RailsTemplateStatementPolicy {
	public static inline final HELPER_STATEMENT_ERROR = "body must be a single `return` expression. "
		+ "This statement would be dropped from the generated ERB, so the template could not see its result. "
		+ "Inline the expression into the returned value, or pass the value as a helper argument.";

	/**
		The markup that a render method or an `HtmlNode.For` render function
		returns. Null when the body returns nothing; the caller reports that.
	**/
	public static function returnedMarkup(expr:TypedExpr):Null<TypedExpr> {
		var unwrapped = unwrap(expr);
		return switch (unwrapped.expr) {
			case TReturn(value):
				// Haxe types `x -> { return node; }` as a `return` inside a `return`.
				value == null ? null : isReturn(value) ? returnedMarkup(value) : unwrap(value);
			case TBlock(exprs):
				if (exprs == null || exprs.length == 0) {
					null;
				} else {
					rejectLeadingStatement(exprs);
					returnedMarkup(exprs[exprs.length - 1]);
				}
			case _: unwrapped;
		}
	}

	static function isReturn(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TReturn(_): true;
			case TBlock(exprs): exprs.length > 0 && isReturn(exprs[exprs.length - 1]);
			case _: false;
		}
	}

	/**
		The single node of a block used where a node is expected. Null for an
		empty block; the caller reports that.
	**/
	public static function blockNode(exprs:Null<Array<TypedExpr>>):Null<TypedExpr> {
		if (exprs == null || exprs.length == 0) {
			return null;
		}
		rejectLeadingStatement(exprs);
		return exprs[exprs.length - 1];
	}

	/**
		The value that a view-local helper returns, and the position of the
		first statement that the value does not include.

		Nothing is reported here. A view class may hold static functions that
		no template uses, so the statement is an error only at a helper call
		(`rejectHelperStatement`).
	**/
	public static function helperReturn(expr:TypedExpr):{body:Null<TypedExpr>, statement:Null<Position>} {
		var unwrapped = unwrap(expr);
		return switch (unwrapped.expr) {
			case TReturn(value): {body: value == null ? null : unwrap(value), statement: null};
			case TBlock(exprs):
				if (exprs == null || exprs.length == 0) {
					{body: null, statement: null};
				} else {
					var inner = helperReturn(exprs[exprs.length - 1]);
					{body: inner.body, statement: exprs.length > 1 ? exprs[0].pos : inner.statement};
				}
			case _: {body: unwrapped, statement: null};
		}
	}

	public static function rejectHelperStatement(owner:String, name:String, statement:Null<Position>):Void {
		if (statement != null) {
			Context.error('View-local helper $owner.$name $HELPER_STATEMENT_ERROR', statement);
		}
	}

	static function rejectLeadingStatement(exprs:Array<TypedExpr>):Void {
		if (exprs.length > 1) {
			Context.error(RubyStringLiteral.TEMPLATE_AST_STATEMENT_ERROR, exprs[0].pos);
		}
	}
}
#end

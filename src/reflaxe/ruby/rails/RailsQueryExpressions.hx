package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import rails.macros.QueryRefs;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.naming.RubyNaming;

/** The compiler services that query lowering needs. **/
typedef RailsQueryExpressionHost = {
	/** Lowers an ordinary value. **/
	final compile:TypedExpr->RubyExpr;

	/** The Ruby constant of a model, for example `Models::Todo`. **/
	final modelPath:ClassType->String;
}

/**
	Lowers typed `Field`, `Expr`, and `Predicate` calls to Arel.

	`Todo.f.title.lower().eq(name)` emits
	`Models::Todo.arel_table[:title].lower.eq(name)`. A value is always an Arel
	argument, so the database adapter quotes it. No method here makes SQL text.

	Each method gives null for a value that is not a direct typed call, for
	example a variable. The caller then compiles the value in the usual way.
**/
class RailsQueryExpressions {
	/** The Haxe names of the comparisons, with the Arel names. **/
	static final COMPARISONS = ["eq" => "eq", "gt" => "gt", "gte" => "gteq", "lt" => "lt", "lte" => "lteq"];

	/** The classes that declare the typed expression calls. **/
	static final OWNERS = [
		"Expr_Impl_",
		"Order_Impl_",
		"FieldTools",
		"NullableFieldTools",
		"Aggregate",
		"Predicate_Impl_"
	];

	/** `Models::Todo.arel_table[:title]` for a column ref. **/
	public static function column(ref:TypedExpr, host:RailsQueryExpressionHost):Null<RubyExpr> {
		var found = QueryRefs.column(ref);
		return found == null ? null : RubyIndex(RubyMember(RubyConstantPath(host.modelPath(found.model)), "arel_table"),
			RubySymbol(RubyNaming.toMethodName(found.name)));
	}

	/** A column, a function of a column, or an aggregate. **/
	public static function expression(expr:TypedExpr, host:RailsQueryExpressionHost):Null<RubyExpr> {
		var value = QueryRefs.strip(expr);
		switch (value.expr) {
			case TBlock(values) if (values.length > 0):
				return expression(values[values.length - 1], host);
			case _:
		}
		var call = typedCall(value);
		if (call == null) {
			return column(value, host);
		}
		if (call.args.length != 1) {
			return null;
		}
		var field = column(call.args[0], host);
		return field == null ? null : switch (call.name) {
			case "field" | "expr": field;
			case "countDistinct": RubyCall(field, "count", [RubyBool(true)]);
			case "lower" | "count" | "sum" | "average" | "minimum" | "maximum": RubyMember(field, call.name);
			case _: null;
		}
	}

	/** A typed comparison such as `Todo.f.id.gt(1)`, or two of them with `and` or `or`. **/
	public static function predicate(expr:TypedExpr, host:RailsQueryExpressionHost):Null<RubyExpr> {
		var call = typedCall(expr);
		if (call != null && call.args.length == 2 && (call.name == "and" || call.name == "or")) {
			var sides = [
				for (side in call.args)
					predicate(side,
						host) ?? Context.error("Write the comparison in the call of `"
							+ call.name
							+ "`, for example Todo.f.stars.gte(3)."
							+ call.name
							+ "(Todo.f.stars.lte(5)). A predicate exists only at compile time.",
							side.pos)
			];
			return RubyCall(sides[0], call.name, [sides[1]]);
		}
		return call == null || call.args.length != 2 ? null : comparison(expression(call.args[0], host), call.name, call.args[1], host);
	}

	/** `left.gt(value)`. `name` is a Haxe comparison name such as `gte`. **/
	public static function comparison(left:Null<RubyExpr>, name:String, value:TypedExpr, host:RailsQueryExpressionHost):Null<RubyExpr> {
		var method = COMPARISONS.get(name);
		return left == null || method == null ? null : RubyCall(left, method, [host.compile(value)]);
	}

	static function typedCall(expr:TypedExpr):Null<{name:String, args:Array<TypedExpr>}> {
		return switch (QueryRefs.strip(expr).expr) {
			case TCall({expr: TField(_, FStatic(_.get() => owner, field))}, args)
				if (OWNERS.contains(owner.name)
					&& StringTools.startsWith(owner.pack.join("."), "rails.active_record")): {name: field.get().name, args: args};
			case _: null;
		}
	}
}
#end

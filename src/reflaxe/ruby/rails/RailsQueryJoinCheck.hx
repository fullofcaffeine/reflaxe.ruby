package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import rails.macros.QueryRefs;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.rails.RailsQueryOrder.NeededJoin;

/**
	Reports a query that reads the columns of an association that it does not
	join (RHX2049).

	`Invoice.where({customer: {name: "Ada"}}).count()` has valid types, but its
	SQL has no `customer` table, so each run raises `StatementInvalid`.

	The check runs when a call executes the query: `count`, `first`, `pluck`, a
	`for` loop, or a `Projection`. A relation that is only built can get its
	join later, so it is not reported.

	Boundary: the whole chain must be visible, from the model class to the last
	call. A scope, `merge`, `or`, a default scope, a relation in a variable, and
	a Rails-owned model can hold a join that the compiler does not see. Then
	nothing is reported. The check has no other way to be wrong, so it is an
	error and not a warning.
**/
class RailsQueryJoinCheck {
	/** The calls that execute a query. The value tells whether the order is part of the SQL. **/
	static final EXECUTES = [
		"count" => false,
		"size" => false,
		"isEmpty" => false,
		"exists" => false,
		"minimum" => false,
		"maximum" => false,
		"sum" => false,
		"average" => false,
		"find" => true,
		"findBy" => true,
		"first" => true,
		"last" => true,
		"pluck" => true,
		"toArray" => true,
		"iterator" => true
	];

	/** The calls that read no column of an association, and that add no join. **/
	static final NEUTRAL = [
		"whereExpr",
		"whereNotExpr",
		"whereIn",
		"whereNotIn",
		"whereBetween",
		"whereNotBetween",
		"whereGt",
		"whereGte",
		"whereLt",
		"whereLte",
		"whereNotGt",
		"whereNotGte",
		"whereNotLt",
		"whereNotLte",
		"whereNull",
		"whereNotNull",
		"whereAssociationIn",
		"limit",
		"offset",
		"distinct",
		"lock",
		"reverseOrder",
		"readOnly",
		"strictLoading",
		"select",
		"preload",
		"all"
	];

	/** Checks `expr` when it is a call that executes a query. **/
	public static function call(expr:TypedExpr):Void {
		var call = QueryRefs.relationCall(expr);
		if (call != null && EXECUTES.exists(call.name)) {
			check(expr, EXECUTES.get(call.name));
		}
	}

	/** Checks a query whose rows are read, for example the source of a `for` loop. **/
	public static function rows(source:TypedExpr):Void {
		check(source, true);
	}

	static function check(query:TypedExpr, ordered:Bool):Void {
		var model = null;
		var needed:Array<NeededJoin> = [];
		var joined:Array<String> = [];
		var source = query;
		while (true) {
			var call = QueryRefs.relationCall(source);
			if (call == null) {
				model = rootModel(source);
				break;
			}
			switch (call.name) {
				case "where" | "whereNot" | "rewhere" | "findBy" | "exists":
					needed = Lambda.flatMap(call.args, nestedCriteria).concat(needed);
				case "order" | "reorder":
					if (ordered) {
						needed = RailsQueryOrder.joinedAssociations(call.args[0]).concat(needed);
					}
					// `reorder` replaces every order before it.
					ordered = ordered && call.name == "order";
				case "joins" | "leftJoins" | "includes" | "eagerLoad":
					var path = QueryRefs.associations(call.args[0]);
					if (path == null) {
						return;
					}
					joined = joined.concat([for (association in path) association.name]);
				case name if (NEUTRAL.contains(name) || (EXECUTES.exists(name) && source == query)):
				case _:
					return;
			}
			source = call.target;
		}
		if (model == null) {
			return;
		}
		for (join in needed) {
			if (!joined.contains(join.name) && RailsAssociationValidator.findAssociation(model, join.name) != null) {
				Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.QUERY_JOIN_MISSING)
					+ "This query uses columns of the association "
					+ join.name
					+ ", but does not join it, so the database reports an unknown column. Add `.joins("
					+ model.name
					+ ".a."
					+ join.name
					+ ")` to the query.",
					join.expr.pos);
			}
		}
	}

	/**
		The associations with criteria of their own: `customer` in
		`{customer: {name: "Ada"}}`. Empty criteria name no column, and Rails
		runs them without the join.
	**/
	static function nestedCriteria(criteria:TypedExpr):Array<NeededJoin> {
		return switch (QueryRefs.strip(criteria).expr) {
			case TObjectDecl(fields): [
					for (field in fields)
						if (QueryRefs.strip(field.expr).expr.match(TObjectDecl(_.length > 0 => true))) {name: field.name, expr: field.expr}
				];
			case _: [];
		}
	}

	/** The model class that starts a query, or null when the model can add its own joins. **/
	static function rootModel(source:TypedExpr):Null<ClassType> {
		return switch (QueryRefs.strip(source).expr) {
			case TTypeExpr(TClassDecl(RubyTypeSnapshots.classOf(_) => model))
				if (!model.isExtern && !Lambda.exists(model.statics.get(), field -> field.meta.has(":railsDefaultScope"))): model;
			case _: null;
		}
	}
}
#end

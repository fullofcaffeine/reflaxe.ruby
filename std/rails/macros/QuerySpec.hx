package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs.QueryJoin;
import reflaxe.macros.UserCode;

/**
	One column that a query facade selects or groups by.

	`path` is the text that the compiler lowers: `name` for a column of the
	source model, and `customer.name` for a column of a joined model, where
	`customer` is the association. `valueType` is `Null<T>` when the column is
	nullable or when `leftJoins` can leave the joined row out.
**/
typedef SpecColumn = {
	final path:String;
	final valueType:Type;
	final joined:Bool;
}

/** One value of a grouped or aggregated row. `reader` is a `RailsQueryRows` name. **/
typedef SpecItem = {
	final key:String;
	final expr:Expr;
	final column:Null<SpecColumn>;
	final valueType:Type;
	final reader:String;
}

/**
	The typed checks that `Projection` and `Group` share.

	A spec belongs to one call, for example
	`Projection.pluck(Invoice.joins(Invoice.a.customer), {...})`. It knows the
	source model and the associations that the source expression joins, and it
	resolves each ref in the call against them. A column of a model that the
	call does not join is an error here, because the database would report an
	unknown column.

	The join must be written in the call itself. For a relation in a variable,
	write `invoices.joins(Invoice.a.customer)` in the call: Rails makes one SQL
	join when a relation joins the same association twice.
**/
class QuerySpec {
	public final model:ClassType;

	final label:String;
	final joins:Array<QueryJoin>;

	/** Reports `label` at `source` when it is not a model class or a relation. **/
	public function new(label:String, source:Expr) {
		this.label = label;
		var typed = UserCode.typeExpr(source);
		model = QueryRefs.sourceModel(typed);
		if (model == null) {
			UserCode.reject(label + " source must be a @:railsModel class or Relation<TModel, TCriteria>.", source);
		}
		joins = QueryRefs.joins(typed);
	}

	/** The column that `expr` names, or null when `expr` is not a generated column ref. **/
	public function column(expr:Expr, subject:String):Null<SpecColumn> {
		var ref = QueryRefs.column(UserCode.typeExpr(expr));
		if (ref == null) {
			return null;
		}
		var join = joinTo(ref.model, subject, expr.pos);
		return join == null ? {path: ref.name, valueType: ref.valueType, joined: false} : {
			path: join.name + "." + ref.name,
			valueType: join.outer ? QueryRefs.nullable(ref.valueType) : ref.valueType,
			joined: true
		};
	}

	/** The columns of `Todo.f.status` or `[Todo.f.status, Todo.f.userId]`. **/
	public function groupColumns(expr:Expr):Array<SpecColumn> {
		var refs = switch (expr.expr) {
			case EArrayDecl(values) if (values.length > 0): values;
			case _: [expr];
		}
		return [
			for (ref in refs) {
				var found = column(ref, label + " field refs");
				if (found == null) {
					UserCode.reject(label + " field must be a generated RailsHx model field ref such as Todo.f.status.", ref);
				}
				found;
			}
		];
	}

	/** The name and value pairs of a spec object. **/
	public function objectFields(spec:Expr):Array<ObjectField> {
		return switch (spec.expr) {
			case EObjectDecl(values) if (values.length > 0): values;
			case _: Context.error(label + " spec must be a non-empty object literal.", spec.pos);
		}
	}

	/**
		A typed aggregate such as `Todo.f.id.count()`, or null for another value.

		`grouped` is the list of group columns, or null for the one row of
		`Projection.aggregate`. That query can have no rows, so its average,
		minimum, and maximum can be null. A sum of no rows is 0, as in the `sum`
		method of Rails.
	**/
	public function aggregate(key:String, expr:Expr, grouped:Null<Array<SpecColumn>>):Null<SpecItem> {
		var typed = UserCode.typeExpr(expr);
		var types = switch (QueryRefs.resolve(typed.t)) {
			case TAbstract(_.get() => {pack: ["rails", "active_record"], name: "Expr"}, [owner, value]): {owner: owner, value: value};
			case _: return null;
		}
		var owner = switch (QueryRefs.resolve(types.owner)) {
			case TInst(_.get() => found, _): found;
			case _: return null;
		}
		var join = joinTo(owner, label + " specs", expr.pos);
		var name = QueryRefs.aggregateName(typed);
		var column = QueryRefs.aggregateColumn(typed);
		if (join != null) {
			requireTableName(join, expr.pos);
		}
		var canBeNull = name != "count" && name != "countDistinct" && name != "sum" && (grouped == null || (join != null && join.outer));
		var valueType = canBeNull ? QueryRefs.nullable(types.value) : name == "sum" ? QueryRefs.withoutNull(types.value) : types.value;
		// The 1.x form: one own column groups own Int columns.
		var plain = grouped != null
			&& grouped.length == 1
			&& !grouped[0].joined
			&& join == null
			&& column != null
			&& TypeTools.toString(QueryRefs.resolve(column.valueType)) == "Int";
		return {
			key: key,
			expr: expr,
			column: null,
			valueType: valueType,
			reader: reader(name, valueType, !plain)
		};
	}

	/**
		How the Ruby value becomes the Haxe type.

		A database gives a sum or an average as a decimal, and SQLite gives a
		minimum date as text. `exact` is false for the 1.x form, which reads the
		value as the database returns it.
	**/
	static function reader(name:Null<String>, type:Type, exact:Bool):String {
		var base = TypeTools.toString(QueryRefs.withoutNull(type));
		return switch (name) {
			case "count" | "countDistinct": "value";
			case "sum": base == "Float" ? "float" : exact ? "int" : "value";
			case "average": QueryRefs.isNullable(type) ? "nullableFloat" : exact ? "float" : "value";
			case "minimum" | "maximum": ["Int", "Float", "String"].contains(base) ? "value" : "column";
			case _: "value";
		}
	}

	/** The join that reaches `target`, or null for the source model. Reports a model that the source does not join. **/
	function joinTo(target:ClassType, subject:String, pos:Position):Null<QueryJoin> {
		if (QueryRefs.sameModel(target, model)) {
			return null;
		}
		var reached = [for (join in joins) if (QueryRefs.sameModel(join.model, target)) join];
		if (reached.length == 1) {
			return reached[0];
		}
		var message = subject + " must belong to the same model as the source";
		if (reached.length > 1) {
			return Context.error(message
				+ ", or to a model that it joins once. "
				+ [for (join in reached) join.name].join(" and ")
					+ " both lead to "
					+ target.name
					+ ", so the column is ambiguous. Join only one of them.",
				pos);
		}
		var associations = QueryRefs.associationsTo(model, target);
		return Context.error(message
			+ ", or to a model that the source joins in this call. "
			+ (associations.length == 0 ? model.name + " has no association that leads to " + target.name + "." : target.name
				+ " is not joined: add `.joins("
				+ model.name
				+ ".a."
				+ associations[0]
				+ ")` to the source."),
			pos);
	}

	/** An aggregate names the table; see `QueryRefs.aliasedTable`. **/
	function requireTableName(join:QueryJoin, pos:Position):Void {
		var table = QueryRefs.aliasedTable(join);
		if (table != null) {
			Context.error(label
				+ " cannot aggregate a column of "
				+ join.model.name
				+ " through "
				+ model.name
				+ "."
				+ join.name
				+ ": Rails can give the joined table \""
				+ table
				+ "\" the name of the association, and the aggregate would then name an unknown table. Start the query from "
				+ join.model.name
				+ ", or use an association that has the name of the table.",
				pos);
		}
	}

	/** `Array<{...}>` of the row type of `items`. **/
	public static function rowsType(row:ComplexType):ComplexType {
		return TPath({pack: [], name: "Array", params: [TPType(row)]});
	}

	public static function rowType(items:Array<{key:String, valueType:Type, pos:Position}>):ComplexType {
		return TAnonymous([
			for (item in items)
				{
					name: item.key,
					access: [],
					kind: FVar(TypeTools.toComplexType(item.valueType), null),
					pos: item.pos
				}
		]);
	}

	public static function strings(values:Array<String>):Expr {
		return {expr: EArrayDecl([for (value in values) macro $v{value}]), pos: Context.currentPos()};
	}

	/** `call` with the type `type`, at `pos`. The runtime stubs return `Dynamic`. **/
	public static function typed(call:Expr, type:ComplexType, pos:Position):Expr {
		return {expr: ECheckType({expr: ECast(call, null), pos: pos}, type), pos: pos};
	}
}
#end

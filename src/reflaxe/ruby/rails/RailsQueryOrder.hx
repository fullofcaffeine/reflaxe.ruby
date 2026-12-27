package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.TypedExpr;
import rails.macros.QueryRefs;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyHashField;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;

/** An association whose columns a query reads, with the place that names it. **/
typedef NeededJoin = {
	final name:String;
	final expr:TypedExpr;
}

/** One part of a typed order. **/
private enum OrderTerm {
	/** `title: :asc`, or `customer: {name: :asc}` for a column of a joined association. **/
	ColumnTerm(association:Null<String>, column:String, direction:String);

	/** An Arel order such as `Todo.arel_table[:title].lower.asc`. **/
	NodeTerm(expr:RubyExpr);
}

/**
	The Ruby arguments of `order` and `reorder` for a typed `Order<TModel>`.

	Columns next to each other make one hash. Ruby takes a hash without braces
	only as the last argument, so an earlier one gets braces:
	`order({id: :desc}, Todo.arel_table[:title].lower.asc)`.
**/
class RailsQueryOrder {
	/**
		`expression` lowers a typed expression such as `Todo.f.title.lower()` to
		Arel, and gives null for another value. The result is null when `order` is
		not a direct typed order, for example a variable.
	**/
	public static function arguments(order:TypedExpr, expression:TypedExpr->Null<RubyExpr>):Null<Array<RubyCallArgument>> {
		var terms = read(order, expression);
		return terms == null ? null : render(terms);
	}

	/** The associations that `order` needs in the query, with the place of each ref. **/
	public static function joinedAssociations(order:TypedExpr):Array<NeededJoin> {
		return switch (orderCall(order)) {
			case {name: "joined", args: [association, _]}:
				var path = QueryRefs.associations(association);
				path == null ? [] : [{name: path[path.length - 1].name, expr: association}];
			case {name: "many", args: [orders]}:
				switch (QueryRefs.strip(orders).expr) {
					case TArrayDecl(values): Lambda.flatMap(values, joinedAssociations);
					case _: [];
				}
			case _: [];
		}
	}

	static function read(order:TypedExpr, expression:TypedExpr->Null<RubyExpr>):Null<Array<OrderTerm>> {
		return switch (orderCall(order)) {
			case {name: direction, args: [value]} if (direction == "asc" || direction == "desc"):
				// `Todo.f.title.asc()` is a plain column. `Todo.f.title.lower().asc()`
				// and `Todo.f.title.expr().asc()` are Arel expressions.
				var column = QueryRefs.columnName(value);
				if (column != null) {
					[ColumnTerm(null, column, direction)];
				} else {
					var node = expression(value);
					node == null ? null : [NodeTerm(RubyMember(node, direction))];
				}
			case {name: "named", args: [value, direction]}:
				var column = QueryRefs.columnName(value);
				switch (QueryRefs.strip(direction).expr) {
					case TConst(TString(name)) if (column != null && (name == "asc" || name == "desc")): [ColumnTerm(null, column, name)];
					case _: null;
				}
			case {name: "joined", args: [association, inner]}:
				var path = QueryRefs.associations(association);
				var terms = read(inner, expression);
				if (path == null || terms == null) {
					Context.error("Order.joined expects a direct association ref and a direct typed order, such as Order.joined(Invoice.a.customer, Customer.f.name.asc()).",
						order.pos);
				}
				var target = path[path.length - 1];
				var table = QueryRefs.aliasedTable(target);
				[
					for (term in terms)
						switch (term) {
							case ColumnTerm(null, column, direction):
								ColumnTerm(target.name, column, direction);
							case NodeTerm(_) if (table != null):
								Context.error("Order.joined cannot sort by an expression of "
									+ target.model.name
									+ " through the association "
									+ target.name
									+ ": Rails can give the joined table \""
									+ table
									+ "\" the name of the association, and the expression would then name an unknown table. Sort by the column itself, such as "
									+ target.model.name
									+ ".f.name.asc().",
									inner.pos);
							case _:
								term;
						}
				];
			case {name: "many", args: [orders]}: many(orders, expression);
			case _: null;
		}
	}

	static function many(orders:TypedExpr, expression:TypedExpr->Null<RubyExpr>):Array<OrderTerm> {
		return switch (QueryRefs.strip(orders).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("Order.many expects at least one typed order.", orders.pos);
				}
				Lambda.flatMap(values, value -> {
					var terms = read(value, expression);
					if (terms == null) {
						Context.error("Order.many expects an array literal of typed field order expressions.", value.pos);
					}
					terms;
				});
			case _:
				Context.error("Order.many expects a static array literal so RailsHx can emit Rails-native order arguments.", orders.pos);
		}
	}

	/** The name and the arguments of a call that makes an order. A receiver is the first argument. **/
	static function orderCall(order:TypedExpr):Null<{name:String, args:Array<TypedExpr>}> {
		return switch (QueryRefs.strip(order).expr) {
			case TCall({expr: TField(_, FStatic(RubyTypeSnapshots.classOf(_) => {pack: ["rails", "active_record", _]}, field))},
				args): {name: field.toString(), args: args};
			case _: null;
		}
	}

	static function render(terms:Array<OrderTerm>):Array<RubyCallArgument> {
		var args:Array<RubyCallArgument> = [];
		var columns:Array<RubyHashField> = [];
		function closeHash():Void {
			if (columns.length > 0) {
				args.push(RubyPositionalArgument(RubySymbolHash(columns)));
				columns = [];
			}
		}
		for (term in terms) {
			switch (term) {
				case NodeTerm(expr):
					closeHash();
					args.push(RubyPositionalArgument(expr));
				case ColumnTerm(association, column, direction):
					var name = RubyNaming.toMethodName(column);
					var field:RubyHashField = {key: name, value: RubySymbol(direction)};
					if (association != null) {
						var key = RubyNaming.toMethodName(association);
						var last = columns[columns.length - 1];
						var open = last != null && last.key == key ? nestedColumns(last.value) : null;
						if (open != null && !hasKey(open, name)) {
							open.push(field);
							continue;
						}
						field = {key: key, value: RubySymbolHash([field])};
					}
					// A Ruby hash has each key once, so a repeated key starts a new one.
					if (hasKey(columns, field.key)) {
						closeHash();
					}
					columns.push(field);
			}
		}
		return args.concat([for (field in columns) RubyKeywordArgument(field.key, field.value)]);
	}

	/** The columns of the last association hash, so that a second column of the same association joins it. **/
	static function nestedColumns(value:RubyExpr):Null<Array<RubyHashField>> {
		return switch (value) {
			case RubySymbolHash(fields): fields;
			case _: null;
		}
	}

	static function hasKey(fields:Array<RubyHashField>, key:String):Bool {
		return Lambda.exists(fields, field -> field.key == key);
	}
}
#end

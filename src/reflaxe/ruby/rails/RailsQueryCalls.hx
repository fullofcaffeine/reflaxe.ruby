package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.TypedExpr;
import rails.macros.QueryRefs;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.compiler.RubyLocalNames;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsQueryColumns.RailsQueryValue;
import reflaxe.ruby.rails.RailsQueryExpressions.RailsQueryExpressionHost;
import reflaxe.ruby.rails.RailsQueryRows.RailsQueryReader;
import reflaxe.ruby.rails.RailsQueryRows.RailsQueryRowValue;

/**
	Lowers the calls that the `Projection` and `Group` macros emit.

	The macros checked the refs, the joins, and the types. This class reads the
	static arrays that they wrote and selects the ActiveRecord calls. An
	argument in another form is a call that an app wrote by hand, and is an error.
**/
class RailsQueryCalls {
	/** True for `Relation.unscope`, `except` and `only`, which name parts of the query. **/
	public static function takesParts(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(_.toString() => "rails.active_record.Relation", _, field): ["unscope", "except", "only"].contains(field.toString());
			case _: false;
		}
	}

	/** The symbols of `QueryPart.order` or `[QueryPart.order, QueryPart.limit]`. **/
	public static function parts(argument:TypedExpr, compile:TypedExpr->RubyExpr):Array<RubyExpr> {
		return switch (unwrapTypedExpr(argument)) {
			case {expr: TArrayDecl(listed)}:
				if (listed.length == 0) {
					Context.error("Name one part of the query or more, for example [QueryPart.order].", argument.pos);
				}
				Lambda.flatMap(listed, part -> parts(part, compile));
			case {t: TInst(_.toString() => "Array", _)}:
				Context.error("Write the list of query parts in the call, for example [QueryPart.order, QueryPart.limit].", argument.pos);
			case part:
				var name = QueryRefs.partName(part);
				[name == null ? RubyCall(compile(part), "to_sym", []) : RubySymbol(name)];
		}
	}

	/** `ProjectionRuntime.pluck`, `group`, or `aggregate`. **/
	public static function projection(name:String, callee:TypedExpr, params:Array<TypedExpr>, names:LocalNameScope, host:RailsQueryExpressionHost):RubyExpr {
		if (params.length > 0) {
			RailsQueryJoinCheck.rows(params[0]);
		}
		return switch (params) {
			case [source, columns, keys] if (name == "pluck"):
				var paths = strings(columns);
				var rowKeys = strings(keys);
				if (paths == null || rowKeys == null || paths.length == 0 || paths.length != rowKeys.length) {
					Context.error("ProjectionRuntime.pluck expects matching static field and key arrays emitted by Projection.pluck.", callee.pos);
				}
				var selected = RailsQueryColumns.select([for (path in paths) ColumnValue(path)]);
				rows(RubyCallableCall(host.compile(source), "pluck", selected.args), [
					for (index => key in rowKeys)
						{key: key, place: selected.places[index], reader: PlainValue}
				], names);
			case [source, columns, keys, values, readers] if (name == "group"):
				var paths = strings(columns);
				var items = rowItems(keys, values, readers, host);
				if (paths == null || paths.length == 0 || items == null) {
					Context.error("ProjectionRuntime.group expects static group fields, matching keys, and an expression array emitted by Projection.group.",
						callee.pos);
				}
				var selected = RailsQueryColumns.select([for (item in items) item.value]);
				var grouped = RubyCallableCall(host.compile(source), "group", RailsQueryColumns.groupBy(paths));
				rows(RubyCallableCall(grouped, "pluck", selected.args), [
					for (index => item in items)
						{key: item.key, place: selected.places[index], reader: item.reader}
				], names);
			case [source, keys, values, readers] if (name == "aggregate"):
				var items = rowItems(keys, values, readers, host);
				var nodes = items == null ? [] : [
					for (item in items)
						switch (item.value) {
							case NodeValue(expr):
								expr;
							case ColumnValue(_):
								null;
						}
				];
				if (nodes.length == 0 || nodes.contains(null)) {
					Context.error("ProjectionRuntime.aggregate expects matching keys and aggregates emitted by Projection.aggregate.", callee.pos);
				}
				RubyLocalNames.syntheticBlockParameter(names, "projection_values", row -> RailsQueryRows.aggregate(host.compile(source), nodes, [
					for (index => item in items)
						{key: item.key, place: index, reader: item.reader}
				], row));
			case _:
				Context.error("ProjectionRuntime." + name + " is only for the Projection macros.", callee.pos);
		}
	}

	/** `GroupRuntime.count` or `countHaving`: a grouped count as a Haxe map. **/
	public static function group(name:String, callee:TypedExpr, params:Array<TypedExpr>, names:LocalNameScope, host:RailsQueryExpressionHost):RubyExpr {
		var path = params.length < 3 ? null : typedStringLiteral(params[1]);
		var keyKind = params.length < 3 ? null : RailsActiveRecordResultLowering.groupCountKeyKind(typedStringLiteral(params[2]));
		var predicate = params.length == 4 ? RailsQueryExpressions.predicate(params[3], host) : null;
		if (name == "countHaving") {
			if (path == null || keyKind == null || predicate == null) {
				Context.error("GroupRuntime.countHaving expects static field/key strings and a typed predicate emitted by Group.countHaving.", callee.pos);
			}
		} else if (path == null || keyKind == null) {
			Context.error("GroupRuntime.count expects static field and key-kind strings emitted by Group.count.", callee.pos);
		}
		RailsQueryJoinCheck.rows(params[0]);
		var grouped = RubyCallableCall(host.compile(params[0]), "group", RailsQueryColumns.groupBy([path]));
		var counted = RubyCall(predicate == null ? grouped : RubyCall(grouped, "having", [predicate]), "count", []);
		return RubyLocalNames.syntheticBlockParameters(names, ["grouped_count_entry", "grouped_count_map"],
			locals -> RailsActiveRecordResultLowering.groupedCount(counted, keyKind, locals[0], locals[1]));
	}

	static function rows(source:RubyExpr, values:Array<RailsQueryRowValue>, names:LocalNameScope):RubyExpr {
		return RubyLocalNames.syntheticBlockParameter(names, "projection_row",
			row -> RailsActiveRecordResultLowering.projection(source, values, row, RubyLocalNames.blockLocal(names, "projection_values")));
	}

	/** The row values of a spec, or null when the arrays do not match. **/
	static function rowItems(keys:TypedExpr, values:TypedExpr, readers:TypedExpr,
			host:RailsQueryExpressionHost):Null<Array<{key:String, value:RailsQueryValue, reader:RailsQueryReader}>> {
		var names = strings(keys);
		var kinds = strings(readers);
		var exprs = elements(values);
		if (names == null || kinds == null || exprs == null || names.length != exprs.length || names.length != kinds.length) {
			return null;
		}
		return [
			for (index => expr in exprs) {
				var path = typedStringLiteral(expr);
				var value = path == null ? RailsQueryExpressions.expression(expr, host) : null;
				if (path == null && value == null) {
					Context.error("Projection specs must use generated RailsHx field refs or typed aggregate expressions, written directly in the spec.",
						expr.pos);
				}
				{
					key: names[index],
					value: path == null ? NodeValue(value) : ColumnValue(path),
					reader: reader(kinds[index], expr, host)
				};
			}
		];
	}

	/** The reader that `rails.macros.QuerySpec` selected by name. **/
	static function reader(name:String, expr:TypedExpr, host:RailsQueryExpressionHost):RailsQueryReader {
		return switch (name) {
			case "int": IntValue;
			case "float": FloatValue;
			case "nullableFloat": NullableFloatValue;
			case "column":
				var column = QueryRefs.aggregateColumn(expr);
				column == null ? PlainValue : AttributeValue(host.modelPath(column.model), RubyNaming.toMethodName(column.name));
			case _: PlainValue;
		}
	}

	static function elements(expr:TypedExpr):Null<Array<TypedExpr>> {
		return switch (QueryRefs.strip(expr).expr) {
			case TArrayDecl(values): values;
			case _: null;
		}
	}

	static function strings(expr:TypedExpr):Null<Array<String>> {
		var values = elements(expr);
		if (values == null) {
			return null;
		}
		var out = [for (value in values) typedStringLiteral(value)];
		return out.contains(null) ? null : out;
	}
}
#end

package rails.active_record;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import rails.macros.QueryRefs;
import rails.macros.QuerySpec;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
#end

/**
	Typed rows of selected columns and aggregates.

	Each method takes a source and an object that names the values. The result
	type is a structure with the same names, and each value has the type of its
	column or aggregate. The source is a model class or a relation. A column can
	also belong to a model that the source joins in the same call:

	```haxe
	Projection.pluck(Invoice.joins(Invoice.a.customer), {
		number: Invoice.f.number,
		customer: Customer.f.name
	});
	```

	The Ruby output is ordinary ActiveRecord: `pluck`, `pick`, `group`, and Arel
	aggregates. A missing join is a compile error. See `rails.macros.QuerySpec`.
**/
class Projection {
	/** One typed row for each database row: `Array<{number:String, customer:String}>`. **/
	public static macro function pluck(source:Expr, ?spec:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(spec, "spec:Expr", [source]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var query = new QuerySpec("Projection.pluck", source);
			var fields = query.objectFields(spec);
			var columns = [
				for (field in fields) {
					var column = query.column(field.expr, "Projection.pluck field refs");
					if (column == null) {
						UserCode.reject("Projection.pluck specs must use generated RailsHx model field refs such as Todo.f.title.", field.expr);
					}
					column;
				}
			];
			var rowType = QuerySpec.rowType([
				for (index => field in fields)
					{key: field.field, valueType: columns[index].valueType, pos: field.expr.pos}
			]);
			var paths = QuerySpec.strings([for (column in columns) column.path]);
			var keys = QuerySpec.strings([for (field in fields) field.field]);
			return QuerySpec.typed(macro rails.active_record.ProjectionRuntime.pluck($source, $paths, $keys), QuerySpec.rowsType(rowType), spec.pos);
		});
		#else
		return macro null;
		#end
	}

	/**
		One typed row for each group. `field` is one column, or an array literal of
		columns. The spec takes the grouped columns and typed aggregates.

		A group key can have any column type: a Bool, a date, an enum, or null.
	**/
	public static macro function group(source:Expr, field:Expr, ?spec:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(spec, "spec:Expr", [source, field]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var query = new QuerySpec("Projection.group", source);
			var grouped = query.groupColumns(field);
			var items = [for (entry in query.objectFields(spec)) groupItem(query, grouped, entry)];
			var paths = QuerySpec.strings([for (column in grouped) column.path]);
			return rows(items, spec.pos, true,
				(keys, values, readers) -> macro rails.active_record.ProjectionRuntime.group($source, $paths, $keys, $values, $readers));
		});
		#else
		return macro null;
		#end
	}

	/**
		One typed row of aggregates over all rows of the source, in one query.

		A count and a sum are never null. An average, a minimum, and a maximum are
		`Null<T>`, because they have no value when the source has no rows.
	**/
	public static macro function aggregate(source:Expr, ?spec:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(spec, "spec:Expr", [source]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var query = new QuerySpec("Projection.aggregate", source);
			var items = [
				for (entry in query.objectFields(spec)) {
					var item = query.aggregate(entry.field, entry.expr, null);
					if (item == null || QueryRefs.aggregateName(UserCode.typeExpr(entry.expr)) == null) {
						UserCode.reject("Projection.aggregate specs must be typed aggregate expressions such as Todo.f.id.count().", entry.expr);
					}
					item;
				}
			];
			return rows(items, spec.pos, false,
				(keys, values, readers) -> macro rails.active_record.ProjectionRuntime.aggregate($source, $keys, $values, $readers));
		});
		#else
		return macro null;
		#end
	}

	#if macro
	static function groupItem(query:QuerySpec, grouped:Array<SpecColumn>, entry:ObjectField):SpecItem {
		var column = query.column(entry.expr, "Projection.group specs");
		if (column != null) {
			if (!Lambda.exists(grouped, group -> group.path == column.path)) {
				Context.error("Projection.group field specs must use the grouped field; use Aggregate.* for selected values.", entry.expr.pos);
			}
			return {
				key: entry.field,
				expr: entry.expr,
				column: column,
				valueType: column.valueType,
				reader: "value"
			};
		}
		var item = query.aggregate(entry.field, entry.expr, grouped);
		if (item == null) {
			UserCode.reject("Projection.group specs must use generated RailsHx field refs or typed aggregate expressions.", entry.expr);
		}
		return item;
	}

	/** The typed call for `items`. `call` builds it from the keys, the values, and the readers. **/
	static function rows(items:Array<SpecItem>, pos:Position, many:Bool, call:(keys:Expr, values:Expr, readers:Expr) -> Expr):Expr {
		var row = QuerySpec.rowType([
			for (item in items)
				{key: item.key, valueType: item.valueType, pos: item.expr.pos}
		]);
		var keys = QuerySpec.strings([for (item in items) item.key]);
		// A grouped column is passed by its path, because a joined column is not
		// a column of the source model.
		var values:Expr = {
			expr: EArrayDecl([
				for (item in items) {
					var value = item.column == null ? item.expr : macro $v{item.column.path};
					macro(cast $value : Dynamic);
				}
			]),
			pos: pos
		};
		var readers = QuerySpec.strings([for (item in items) item.reader]);
		return QuerySpec.typed(call(keys, values, readers), many ? QuerySpec.rowsType(row) : row, pos);
	}
	#end
}

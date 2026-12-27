package rails.active_record;

/**
	Typed aggregate expression builders for RailsHx ActiveRecord queries.

	These functions intentionally return `Expr<TModel, TValue>` instead of an
	app-facing Arel node. Haxe keeps the model/value type available for
	predicates such as `Aggregate.count(Todo.f.id).gt(1)`, while the compiler
	lowers the token to Rails/Arel Ruby such as
	`Models::Todo.arel_table[:id].count`.
**/
class Aggregate {
	public static function count<TModel, TValue>(field:Field<TModel, TValue>):Expr<TModel, Int> {
		return new Expr("count:" + field.name);
	}

	/** The number of different values. Use it to count rows of the source when a join repeats them. **/
	public static function countDistinct<TModel, TValue>(field:Field<TModel, TValue>):Expr<TModel, Int> {
		return new Expr("count_distinct:" + field.name);
	}

	/** `TValue:Float` accepts an `Int` or a `Float` column, and the sum has the type of the column. **/
	public static function sum<TModel, TValue:Float>(field:Field<TModel, TValue>):Expr<TModel, TValue> {
		return new Expr("sum:" + field.name);
	}

	public static function average<TModel, TValue:Float>(field:Field<TModel, TValue>):Expr<TModel, Float> {
		return new Expr("average:" + field.name);
	}

	public static function minimum<TModel, TValue>(field:Field<TModel, TValue>):Expr<TModel, TValue> {
		return new Expr("minimum:" + field.name);
	}

	public static function maximum<TModel, TValue>(field:Field<TModel, TValue>):Expr<TModel, TValue> {
		return new Expr("maximum:" + field.name);
	}
}

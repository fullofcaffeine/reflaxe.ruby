package rails.active_record;

/**
	The `FieldTools` helpers for a nullable column, such as `Todo.f.notes`.

	A comparison takes a value that is not null, because SQL does not match a
	null row with `=` or `>`. Use `whereNull` and `whereNotNull` to test for
	null. An average, a minimum, and a maximum can be null, because every row
	of a group can have a null value. A sum of only null values is 0.
**/
class NullableFieldTools {
	public static function lower<TModel>(field:NullableField<TModel, String>):Expr<TModel, Null<String>> {
		return new Expr("lower:" + field.name);
	}

	public static function eq<TModel, TValue>(field:NullableField<TModel, TValue>, value:TValue):Predicate<TModel> {
		return new Predicate(field.name + ":eq");
	}

	public static function gt<TModel, TValue>(field:NullableField<TModel, TValue>, value:TValue):Predicate<TModel> {
		return new Predicate(field.name + ":gt");
	}

	public static function gte<TModel, TValue>(field:NullableField<TModel, TValue>, value:TValue):Predicate<TModel> {
		return new Predicate(field.name + ":gteq");
	}

	public static function lt<TModel, TValue>(field:NullableField<TModel, TValue>, value:TValue):Predicate<TModel> {
		return new Predicate(field.name + ":lt");
	}

	public static function lte<TModel, TValue>(field:NullableField<TModel, TValue>, value:TValue):Predicate<TModel> {
		return new Predicate(field.name + ":lteq");
	}

	/** The number of rows with a value: SQL does not count a null. **/
	public static function count<TModel, TValue>(field:NullableField<TModel, TValue>):Expr<TModel, Int> {
		return new Expr("count:" + field.name);
	}

	public static function countDistinct<TModel, TValue>(field:NullableField<TModel, TValue>):Expr<TModel, Int> {
		return new Expr("count_distinct:" + field.name);
	}

	public static function sum<TModel, TValue:Float>(field:NullableField<TModel, TValue>):Expr<TModel, TValue> {
		return new Expr("sum:" + field.name);
	}

	public static function average<TModel, TValue:Float>(field:NullableField<TModel, TValue>):Expr<TModel, Null<Float>> {
		return new Expr("average:" + field.name);
	}

	public static function minimum<TModel, TValue>(field:NullableField<TModel, TValue>):Expr<TModel, Null<TValue>> {
		return new Expr("minimum:" + field.name);
	}

	public static function maximum<TModel, TValue>(field:NullableField<TModel, TValue>):Expr<TModel, Null<TValue>> {
		return new Expr("maximum:" + field.name);
	}
}

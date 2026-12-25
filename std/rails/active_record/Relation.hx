package rails.active_record;

import rails.action_controller.PermittedParams.PermittedModelParams;

/**
	Typed ActiveRecord::Relation facade.

	Methods are typed for Haxe authoring and lower to normal Rails relation calls.

	`@:rubyEnumerable` tells the compiler that the Ruby value has `each`, so a
	Haxe `for` over a relation emits `relation.each do |row|`. Rails sends
	`each`, `map`, `length` and `[]` of a relation to its loaded records, so
	`each` visits the rows that the generic Haxe iterator bridge would read.
**/
@:rubyEnumerable
extern class Relation<TModel, TCriteria> {
	@:overload(function(predicate:Predicate<TModel>):Relation<TModel, TCriteria> {})
	public function where(criteria:TCriteria):Relation<TModel, TCriteria>;
	@:overload(function(predicate:Predicate<TModel>):Relation<TModel, TCriteria> {})
	public function whereNot(criteria:TCriteria):Relation<TModel, TCriteria>;
	public function whereExpr(predicate:Predicate<TModel>):Relation<TModel, TCriteria>;
	public function whereNotExpr(predicate:Predicate<TModel>):Relation<TModel, TCriteria>;
	public function whereSql(fragment:Sql<TModel, SqlWhere>):Relation<TModel, TCriteria>;
	public function whereNotSql(fragment:Sql<TModel, SqlWhere>):Relation<TModel, TCriteria>;
	public function whereIn<TValue>(field:Field<TModel, TValue>, values:Array<TValue>):Relation<TModel, TCriteria>;
	public function whereNotIn<TValue>(field:Field<TModel, TValue>, values:Array<TValue>):Relation<TModel, TCriteria>;
	public function whereBetween<TValue>(field:Field<TModel, TValue>, min:TValue, max:TValue):Relation<TModel, TCriteria>;
	public function whereNotBetween<TValue>(field:Field<TModel, TValue>, min:TValue, max:TValue):Relation<TModel, TCriteria>;
	public function whereGt<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereGte<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereLt<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereLte<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereNotGt<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereNotGte<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereNotLt<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereNotLte<TValue>(field:Field<TModel, TValue>, value:TValue):Relation<TModel, TCriteria>;
	public function whereNull<TValue>(field:NullableField<TModel, TValue>):Relation<TModel, TCriteria>;
	public function whereNotNull<TValue>(field:NullableField<TModel, TValue>):Relation<TModel, TCriteria>;
	public function rewhere(criteria:TCriteria):Relation<TModel, TCriteria>;
	@:native("or")
	public function or(other:Relation<TModel, TCriteria>):Relation<TModel, TCriteria>;
	public function merge(other:Relation<TModel, TCriteria>):Relation<TModel, TCriteria>;
	public function order(order:Order<TModel>):Relation<TModel, TCriteria>;
	public function reorder(order:Order<TModel>):Relation<TModel, TCriteria>;
	public function orderSql(fragment:Sql<TModel, SqlOrder>):Relation<TModel, TCriteria>;
	public function reorderSql(fragment:Sql<TModel, SqlOrder>):Relation<TModel, TCriteria>;
	public function limit(count:Int):Relation<TModel, TCriteria>;
	public function offset(count:Int):Relation<TModel, TCriteria>;
	public function distinct():Relation<TModel, TCriteria>;
	public function none():Relation<TModel, TCriteria>;
	public function lock(?strength:Lock):Relation<TModel, TCriteria>;
	@:native("reverse_order")
	public function reverseOrder():Relation<TModel, TCriteria>;
	@:native("readonly")
	public function readOnly():Relation<TModel, TCriteria>;
	public function select<TValue>(field:Field<TModel, TValue>):Relation<TModel, TCriteria>;
	public function includes<TTarget>(association:Association<TModel, TTarget>):Relation<TModel, TCriteria>;
	public function preload<TTarget>(association:Association<TModel, TTarget>):Relation<TModel, TCriteria>;
	public function joins<TTarget>(association:Association<TModel, TTarget>):Relation<TModel, TCriteria>;

	/** `LEFT OUTER JOIN`: keeps the rows that have no associated row. **/
	@:native("left_joins")
	public function leftJoins<TTarget>(association:Association<TModel, TTarget>):Relation<TModel, TCriteria>;

	/**
		The rows whose associated row is in `related`, as one SQL subquery:
		`Invoice.where({disputed: true}).whereAssociationIn(Invoice.a.customer, Customer.active())`
		emits `.where(customer: Customer.active)`. It needs no join, and a
		`hasMany` association does not repeat a row.
	**/
	public function whereAssociationIn<TTarget, TTargetCriteria>(association:Association<TModel, TTarget>,
		related:Relation<TTarget, TTargetCriteria>):Relation<TModel, TCriteria>;

	/** Removes one part of the query: `todos.unscope(QueryPart.order)`. **/
	public function unscope(part:QueryPart):Relation<TModel, TCriteria>;

	/** The same query without these parts: `todos.except([QueryPart.order, QueryPart.limit])`. **/
	public function except(parts:Array<QueryPart>):Relation<TModel, TCriteria>;

	/** A query with only these parts: `todos.only([QueryPart.where])`. **/
	public function only(parts:Array<QueryPart>):Relation<TModel, TCriteria>;

	/** Rails raises `StrictLoadingViolationError` when code reads an association that the query did not load. **/
	@:native("strict_loading")
	public function strictLoading():Relation<TModel, TCriteria>;

	@:native("eager_load")
	public function eagerLoad<TTarget>(association:Association<TModel, TTarget>):Relation<TModel, TCriteria>;
	@:overload(function(id:String):TModel {})
	public function find(id:Int):TModel;
	@:native("find_by")
	public function findBy(criteria:TCriteria):Null<TModel>;
	@:native("exists?")
	public function exists(?criteria:TCriteria):Bool;
	public function count():Int;

	/**
		A new record with the conditions of the relation and the permitted params:
		`user.todos.build(permit(Todo, [title]))` belongs to `user`. Call `save`
		to store it.
	**/
	public function build(params:PermittedModelParams<TModel>):TModel;

	/** `build` and `save` in one call. `persisted()` on the result is false when a validation failed. **/
	public function create(params:PermittedModelParams<TModel>):TModel;

	/** Rails `size`: the loaded length, or a `COUNT` query when not loaded. **/
	public function size():Int;

	/** Rails `empty?`: true when the relation has no rows. **/
	@:native("empty?")
	public function isEmpty():Bool;

	public function first():Null<TModel>;
	public function last():Null<TModel>;
	public function pluck<TValue>(field:Field<TModel, TValue>):Array<TValue>;
	public function minimum<TValue>(field:Field<TModel, TValue>):Null<TValue>;
	public function maximum<TValue>(field:Field<TModel, TValue>):Null<TValue>;
	@:overload(function(field:Field<TModel, Float>):Float {})
	public function sum(field:Field<TModel, Int>):Int;
	@:overload(function(field:Field<TModel, Float>):Null<Float> {})
	public function average(field:Field<TModel, Int>):Null<Float>;

	@:native("to_a")
	public function toArray():Array<TModel>;

	/**
		Makes a relation usable in an HHX `<for>` tag and in a Haxe `for` loop.

		Haxe accepts any value with an `iterator()` method as `Iterable<TModel>`.
		Ruby relations have no `iterator` method, and none is called:
		`<for ${todo in user.todos}>` and a Haxe `for (todo in user.todos)` both
		emit `user.todos.each do |todo|`. Haxe `break`, `continue` and `return`
		become Ruby `break`, `next` and `return` in that block. The first pass
		loads the rows, once.
	**/
	public function iterator():Iterator<TModel>;
}

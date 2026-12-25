package rails.active_record;

/**
	A part of a relation that `Relation.unscope` and `except` remove, or that
	`only` keeps.

	`todos.unscope(QueryPart.order)` emits `todos.unscope(:order)`. `where` removes every
	condition, also one that limits the rows to the current user or tenant.
	Start from the model again when a query must not have that effect.

	The names are lowercase, so an import does not hide the class `Order` or
	`Lock` of this package.
**/
enum abstract QueryPart(String) to String {
	var where = "where";
	var order = "order";
	var limit = "limit";
	var offset = "offset";
	var joins = "joins";
	var leftJoins = "left_outer_joins";
	var includes = "includes";
	var lock = "lock";
}

package rails.active_record;

/**
	Typed extern for `ActiveRecord::NestedAttributes::TooManyRecords`.

	Rails raises it when a request has more nested records than the `limit` of
	`@:acceptsNestedAttributes`. Nothing is saved.
**/
@:native("ActiveRecord::NestedAttributes::TooManyRecords")
extern class TooManyRecords extends ruby.StandardError {}

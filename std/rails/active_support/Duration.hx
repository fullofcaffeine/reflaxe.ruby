package rails.active_support;

/**
	Typed view of Rails' `ActiveSupport::Duration`: the value of `2.days` in Ruby.

	`using rails.active_support.Durations;` makes one from a number. A duration of
	a day or more follows the calendar and the time zone, as in Rails. Open numeric
	arithmetic and the parts of a duration are outside this facade.
**/
@:rubyRequire("active_support")
@:rubyRequire("active_support/time")
@:native("ActiveSupport::Duration")
extern class Duration {
	/** The time this long before now, in the zone of the app. **/
	public function ago():TimeWithZone;

	/** The time this long after now, in the zone of the app. **/
	@:native("from_now")
	public function fromNow():TimeWithZone;

	/** `1.day + 2.hours`. **/
	@:native("+")
	public function plus(other:Duration):Duration;

	/** The length in whole seconds. A month and a year have their mean length. **/
	@:native("to_i")
	public function toSeconds():Int;
}

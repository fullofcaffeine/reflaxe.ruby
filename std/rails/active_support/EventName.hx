package rails.active_support;

/**
	The name of an `ActiveSupport::Notifications` event, with the type of its
	payload. Declare it once and use it to publish and to subscribe:

	```haxe
	public static inline final shipped:EventName<TodoShipPayload> = EventName.named("todo.shipped");
	```

	A plain `String` has no payload type, so a misspelled event name or a wrong
	payload in `instrument("todo.shiped", {...})` compiles. Earlier releases
	declared `from String`, so major 1 keeps it.
	`-D reflaxe_ruby_strict_event_names` removes the conversion. There is no
	warning without the define: a deprecated `@:from` function would report the
	conversion, but it does not work in a `switch` over an event name, which
	compiled before.
**/
abstract EventName<TPayload>(String) to String
	#if !reflaxe_ruby_strict_event_names from String
	#end
{
	public inline function new(value:String) {
		this = value;
	}

	public static inline function named<TPayload>(name:String):EventName<TPayload> {
		return new EventName<TPayload>(name);
	}
}

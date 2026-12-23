import rails.active_support.EventName;
import rails.active_support.NotificationEvent;
import rails.active_support.Notifications;
import rails.active_support.Subscription;

typedef TodoShipPayload = {
	var listId:String;
	var count:Int;
}

class TodoEvents {
	public static inline final shipped:EventName<TodoShipPayload> = EventName.named("todo.shipped");
}

// Rails example: `ActiveSupport::Notifications` with a typed payload.
//
// Demonstrates: typed Rails instrumentation around app code while generated
// Ruby stays ActiveSupport::Notifications-native.
// Mistake prevented: an `instrument` call and a subscriber that disagree on
// the payload fields.
// In plain Rails (general knowledge): the payload is a plain hash. A
// subscriber that reads a missing key gets nil.
// Type safety: `TodoEvents.shipped` carries the `TodoShipPayload` shape, so
// instrument payloads and subscriber payload reads are checked by Haxe. The
// `EventName.named(...)` call is the one place with the name as a String. A
// misspelled `TodoEvents.shiped` does not compile.
// Try it: change `count: 2` to `count: "2"` -> String should be Int
// Negative fixtures: `scripts/ci/instrumentation-smoke.js` (`invalidPayload`,
// `invalidSubscriber`, `invalidSubscription`).
// IntelliSense: editors should complete `Notifications.instrument`,
// `Notifications.subscribe`, `event.payload.listId`, and `event.duration`.
// Rails output: calls lower to `ActiveSupport::Notifications.instrument` and
// `ActiveSupport::Notifications.subscribe` with normal Rails payload hashes.
class Main {
	public static function main():Void {
		var subscription:Subscription = Notifications.subscribe(TodoEvents.shipped, function(event:NotificationEvent<TodoShipPayload>):Void {
			Sys.println(event.payload.listId + ":" + Std.string(event.payload.count));
		});

		var label = Notifications.instrument(TodoEvents.shipped, {listId: "open", count: 2}, function():String {
			return "instrumented";
		});
		Sys.println(label);
		Notifications.unsubscribe(subscription);
	}
}

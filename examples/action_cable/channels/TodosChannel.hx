package channels;

import rails.ActionCable;
import rails.action_cable.Action;
import rails.action_cable.Channel;
import rails.action_cable.Stream;
import rails.action_cable.SubscriptionParam;

typedef TodoSubscriptionParams = {
	var listId:String;
}

typedef TodoBroadcast = {
	var title:String;
	var completed:Bool;
}

typedef TodoPingPayload = {
	var title:String;
}

class TodoCable {
	// Demonstrates: subscription params are explicit typed tokens. The value
	// still lowers to Rails' normal `params["list_id"]`, but raw strings cannot
	// satisfy `param(...)` elsewhere.
	public static inline function listId():SubscriptionParam<String> {
		return SubscriptionParam.named("listId");
	}

	public static inline function listStream(listId:String):Stream<TodoBroadcast> {
		return Stream.named("todos:" + listId);
	}

	public static inline function pingAction():Action<TodoPingPayload> {
		return Action.named("ping");
	}
}

// Demonstrates: a Haxe-authored ActionCable channel that emits a normal
// ActionCable::Channel::Base subclass.
// Type safety: subscription params use `SubscriptionParam<T>`, stream names carry
// their broadcast payload type, and `ActionCable.broadcast(...)` rejects payloads
// that do not match `TodoBroadcast`. Client action tokens such as
// `TodoCable.pingAction()` keep `subscription.perform(...)` payloads typed too.
// Runtime seam: the `"reject"` list id demonstrates Rails-native subscription
// rejection via the typed `reject()` helper; `unsubscribed()` demonstrates
// stream cleanup through `stop_all_streams`. Only public methods are actions a
// client can `perform`; the private `reply` helper is not, and neither are the
// lifecycle callbacks `subscribed` and `unsubscribed`: ActionCable calls them
// without a receiver, so the compiler emits them below the Ruby `private` line
// although they are public here.
// IntelliSense: editors should complete `param`, `streamFrom`, `transmit`,
// `stopAllStreams`, and the typed `TodoCable` refs.
// Rails output: generated Ruby calls `stream_from`, `transmit`,
// `reject`, `stop_all_streams`, and `ActionCable.server.broadcast`.

@:railsChannel
class TodosChannel extends Channel<TodoSubscriptionParams, TodoBroadcast> {
	public function subscribed():Void {
		// `connection(...)` reads the typed connection identifier, so `user` is a
		// `CurrentCableUser`; it lowers to the Rails identifier reader
		// `current_user`. A subscription without a user is rejected.
		var user = connection(ApplicationCableConnection.currentUser);
		var listId = param(TodoCable.listId());
		if (user == null || listId == "reject") {
			reject();
			return;
		}
		streamFrom(TodoCable.listStream(listId));
	}

	public function unsubscribed():Void {
		stopAllStreams();
	}

	public function ping():Void {
		reply({title: "pong", completed: false});
	}

	// A private helper. The compiler emits it below a Ruby `private` line, so
	// it is not in the channel's action list: a client `perform("reply", ...)`
	// is refused (ActionCable logs "Unable to process TodosChannel#reply") and
	// cannot make the server transmit a payload of the client's choosing. A
	// public method here would be an action that any subscriber can call.
	function reply(payload:TodoBroadcast):Void {
		transmit(payload);
	}

	public static function announce(listId:String, title:String):Void {
		ActionCable.broadcast(TodoCable.listStream(listId), {
			title: title,
			completed: false
		});
	}
}

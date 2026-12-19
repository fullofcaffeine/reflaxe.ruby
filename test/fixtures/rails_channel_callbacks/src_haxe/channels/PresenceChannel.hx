package channels;

import rails.action_cable.Channel;
import rails.action_cable.Stream;

typedef PresenceParams = {}

typedef PresenceEvent = {
	var event:String;
}

// Fixture: the ActionCable lifecycle callbacks of a channel
// (haxe_ruby-fj0j.42).
//
// ActionCable runs every public instance method of a channel as an action that
// a client can `perform`. `subscribed` and `leave` are public in Haxe, but the
// compiler emits both below the Ruby `private` line: ActionCable calls
// `subscribed` and `unsubscribed` without a receiver, so they still run, and a
// client can no longer perform them. `leave` has the Ruby name `unsubscribed`,
// and the Ruby name decides. `appear` stays a public action.
//
// The static method `replay` calls `subscribed` on a channel object that is not
// `self`. Ruby refuses that call for a private method, so the compiler lowers it
// to `channel.__send__(:subscribed)`.

@:railsChannel
class PresenceChannel extends Channel<PresenceParams, PresenceEvent> {
	public function subscribed():Void {
		streamFrom(Stream.named("presence"));
		transmit({event: "joined"});
	}

	@:native("unsubscribed")
	public function leave():Void {
		stopAllStreams();
	}

	public function appear():Void {
		transmit({event: "appeared"});
	}

	public static function replay(channel:PresenceChannel):Void {
		channel.subscribed();
	}
}

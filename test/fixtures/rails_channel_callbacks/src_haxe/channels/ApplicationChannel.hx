package channels;

import channels.PresenceChannel;
import rails.action_cable.Channel;

// The parent of the channels of this app. It has no `@:railsChannel` and no
// `subscribed`, because no client subscribes to it. The compiler still writes an
// ActionCable class, and `announce` is private, so a client cannot perform it.
class ApplicationChannel extends Channel<PresenceParams, PresenceEvent> {
	function announce(event:String):Void {
		transmit({event: event});
	}
}

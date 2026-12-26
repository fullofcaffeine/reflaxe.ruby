package channels;

// A channel that extends a channel: `RoomPresenceChannel < PresenceChannel`.
@:railsChannel
class RoomPresenceChannel extends PresenceChannel {
	override public function subscribed():Void {
		super.subscribed();
		announce("room");
	}
}

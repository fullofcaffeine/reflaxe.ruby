import channels.PresenceChannel;
import channels.RoomPresenceChannel;

// Fixture entry point for the `rails_channel_callbacks` snapshot case
// (scripts/ci/snapshot-harness.js). The snapshot pins the `private` section of
// the channel, which holds the public Haxe lifecycle callbacks, and the
// `__send__` call of the static method. `npm run test:action-cable` runs the
// channel in Rails. Ruby output: `app/channels/presence_channel.rb`.
@:rubyNoEmit
class Main {
	static function main() {
		var room:Class<RoomPresenceChannel> = RoomPresenceChannel;
		var channel:PresenceChannel = null;
		if (channel != null) {
			PresenceChannel.replay(channel);
		}
	}
}

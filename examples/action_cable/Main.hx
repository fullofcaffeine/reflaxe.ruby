import channels.TodosChannel;
import test_haxe.channels.ApplicationCableConnectionHaxeTest;
import test_haxe.channels.TodosChannelHaxeTest;

// Rails example: ActionCable channel with a typed broadcast payload.
//
// Demonstrates: `channels/TodosChannel.hx` emits a normal
// `ActionCable::Channel::Base` subclass. Stream names carry the payload type,
// so `ActionCable.broadcast(...)` accepts only a `TodoBroadcast`.
// Mistake prevented: a payload with a missing field or a field of the wrong
// type.
// In plain Rails (general knowledge): `ActionCable.server.broadcast` sends any
// hash. Nothing fails on the server; the browser code receives the bad payload.
// Try it: in `TodosChannel.announce`, change `completed: false` to
// `completed: "no"` -> String should be Bool
// Negative fixtures: `scripts/ci/action-cable-smoke.js` (`invalidPayload`,
// `invalidParam`, `invalidChannel`, `invalidRawStream` and others).
// Rails output: `app/channels/todos_channel.rb` and
// `app/channels/application_cable/connection.rb`.
class Main {
	public static function main():Void {
		TodosChannel.announce("open", "Typed cable payload");
	}
}

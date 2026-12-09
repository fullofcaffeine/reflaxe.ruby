package test_haxe.channels;

import channels.ApplicationCableConnection;
import channels.TodosChannel;
import channels.TodosChannel.TodoBroadcast;
import channels.TodosChannel.TodoCable;
import channels.TodosChannel.TodoSubscriptionParams;
import rails.test.ChannelTestCase;

/**
	Haxe-authored channel test proving that subscription params and stream names
	stay tied to `TodosChannel`'s typed contract. RailsHx emits an ordinary
	`ActionCable::Channel::TestCase`; Rails itself performs the subscription and
	stream assertion.

	`TodosChannel.subscribed` reads the connection's `currentUser`, so each test
	first sets it with `stubConnection`. The identifier token types the value:
	a value that is not a `CurrentCableUser` does not compile.
**/
@:railsChannelTest(channels.TodosChannel)
@:railsTest("channels/todos_channel_haxe_test")
@:keep
class TodosChannelHaxeTest extends ChannelTestCase<TodoSubscriptionParams, TodoBroadcast> {
	@:test
	public function subscribesToTheTypedStream():Void {
		stubConnection(ApplicationCableConnection.currentUser, {id: 42});
		subscribe({listId: "open"});
		assertHasStream(TodoCable.listStream("open"));
	}

	@:test
	public function unsubscribeClearsTheTypedStream():Void {
		stubConnection(ApplicationCableConnection.currentUser, {id: 42});
		subscribe({listId: "open"});
		unsubscribe();
		assertNoStreams();
	}
}

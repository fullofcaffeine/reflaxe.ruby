# RailsHx ActionCable Guide

RailsHx ActionCable support is a typed Haxe authoring layer for normal Rails
channels and subscriptions. The compiler emits `ActionCable::Channel::Base`
subclasses and JavaScript client code calls the standard ActionCable
`consumer.subscriptions.create(...)` API.

For the broader RailsHx Hotwire direction, including how ActionCable payloads
should connect to typed Turbo Stream targets, HHX partial locals, generated
client subscription helpers, and Playwright hooks, see
[RailsHx Full-Stack Hotwire Design](railshx-full-stack-hotwire-design.md).

## Server Channels

Annotate a Haxe class with `@:railsChannel` and extend
`rails.action_cable.Channel<TParams, TPayload>`:

```haxe
import rails.ActionCable;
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

class TodoCable {
	public static inline function listId():SubscriptionParam<String> {
		return SubscriptionParam.named("listId");
	}

	public static inline function listStream(listId:String):Stream<TodoBroadcast> {
		return Stream.named("todos:" + listId);
	}
}

@:railsChannel
class TodosChannel extends Channel<TodoSubscriptionParams, TodoBroadcast> {
	public function subscribed():Void {
		var listId = param(TodoCable.listId());
		if (listId == "reject") {
			reject();
			return;
		}
		streamFrom(TodoCable.listStream(listId));
	}

	public function unsubscribed():Void {
		stopAllStreams();
	}

	public static function announce(listId:String, title:String):Void {
		ActionCable.broadcast(TodoCable.listStream(listId), {
			title: title,
			completed: false
		});
	}
}
```

Generated Ruby stays Rails-native:

```ruby
class TodosChannel < ActionCable::Channel::Base
  def self.announce(list_id, title)
    ActionCable.server.broadcast "todos:#{list_id}", { title: title, completed: false }
  end

  private

  def subscribed
    list_id = params["list_id"]
    stream_from "todos:#{list_id}"
  end

  def unsubscribed
    stop_all_streams
  end
end
```

The exact temporary variable names may differ, but the important contract is the
same: Rails owns channel runtime behavior. `subscribed` and `unsubscribed` are
below `private`, as in `ActionCable::Channel::Base`; the next section says why.

### Actions And Private Methods

A client can `perform` every public instance method of a channel: ActionCable
runs any name in the channel's `action_methods`, and needs no route. Declare
the actions that clients may call `public`, and declare helpers without
`public`. The compiler emits each private Haxe instance method below one Ruby
`private` line, so ActionCable refuses a client `perform` of it and logs
`Unable to process TodosChannel#reply`:

```ruby
class TodosChannel < ActionCable::Channel::Base
  def ping()
    self.reply({"title" => "pong", "completed" => false})
  end
  private
  def reply(payload)
    self.transmit(payload)
  end
end
```

Earlier releases emitted every method as public, so any subscriber could call a
helper such as `reply` and make the server transmit a payload of its choosing
(`haxe_ruby-fj0j.41`). `npm run test:action-cable` proves in Rails that a
`perform` of the private helper transmits nothing.

The lifecycle callbacks `subscribed` and `unsubscribed` are private Ruby
methods too, also when they are `public` in Haxe, as the `@:railsChannel`
check asks. ActionCable declares both private in `ActionCable::Channel::Base`,
but its `action_methods` lists each public method that a channel defines, so a
public `def subscribed` (as in a channel from the Rails generator) is an
action: a client could perform `unsubscribed` to stop its streams and run the
cleanup code while it stays subscribed, or `subscribed` to run the
subscription code again without the `before_subscribe` callbacks. ActionCable
calls both callbacks without a receiver, so they run as private methods. The
Ruby name decides: a method with `@:native("unsubscribed")` is the callback.
A Haxe call of a public callback on another channel object, for example in a
static method, compiles to `channel.__send__(:subscribed)`. `receive` stays
public, because it is the action that ActionCable runs for a client message
without an action name.

Earlier releases emitted public callbacks as public Ruby methods
(`haxe_ruby-fj0j.42`). `npm run test:action-cable` proves in Rails that
ActionCable runs neither callback for a client `perform`, and the
`rails_channel_callbacks` snapshot pins the emitted channel.

ActionCable connections are not changed. ActionCable calls `connect` and
`disconnect` only when `respond_to?` is true, which it is not for a private
method, so a connection keeps its methods public. No client can call a
connection method by name.

### Channel State

The compiler declares each instance variable with `attr_accessor`, and the
reader and the writer are methods. Declare the state of a channel without
`public`: the accessor of a private Haxe variable is below the Ruby `private`
line, so a client cannot perform `count` or `count=`. A public variable that
only the channel writes, `public var total(default, null)`, gets a public
`attr_reader` and a private `attr_writer`:

```ruby
class TallyChannel < ActionCable::Channel::Base
  attr_reader :total
  def bump()
    self.count = (self.count + 1)
    ...
  end
  def self.copy_count(from, to)
    to.__send__(:count=, from.__send__(:count))
    ...
  end
  private
  attr_accessor :count
  attr_writer :total
  ...
end
```

`self.count` works because Ruby allows a call of a private accessor on `self`.
Haxe also lets the class reach the variable of another channel object, in an
instance method (`other.count`) or a static method; the compiler writes those
accesses with `__send__`. A connection keeps public accessors by default,
because no client can call a connection method by name and Ruby code may call
them; under `-D reflaxe_ruby_private_members` their accessors are below
`private` too, and `connect` stays public.

Earlier releases declared every accessor public. ActionCable then listed
`count` and `count=` as actions, and a client `perform("count=", ...)`
replaced the value with the client's data Hash; the next `bump` raised
`NoMethodError` (`haxe_ruby-fj0j.43`). A variable that you declare `public`
with a public writer stays public, and the compiler warns (`RHX2033`) because
a client can perform its writer; `-D reflaxe_ruby_strict_public_artifact_variables`
makes the warning an error. `npm run test:action-cable` runs the
`rails_private_state` fixture's channel, and its connection with and without
the define, in Rails.

## Type Safety

`SubscriptionParam<T>` keeps channel params typed at the Haxe boundary. A
`SubscriptionParam<String>` cannot be assigned to an `Int` without a compile
error. Plain strings do not satisfy `param(...)`; define shared keys with
`SubscriptionParam.named(...)`.

`Stream<TPayload>` carries the broadcast payload shape. If
`TodoCable.listStream(...)` returns `Stream<TodoBroadcast>`, then
`ActionCable.broadcast(...)` must receive a `TodoBroadcast` payload. Missing
fields such as `completed` fail during Haxe compilation. Plain strings do not
satisfy `streamFrom(...)` or `ActionCable.broadcast(...)`; use
`Stream.named(...)` at a typed boundary.

`@:railsChannel` also requires an instance `subscribed()` method so an empty
channel does not silently compile as a broken Rails channel.

Channel lifecycle helpers stay Rails-native. `reject()` lowers to Rails'
subscription rejection, and `stopAllStreams()` lowers to `stop_all_streams`.
Runtime tests use Rails' own `ActionCable::Channel::TestCase` helpers to assert
`subscription.rejected?`, stream confirmation, and unsubscribe cleanup; Rails
still owns the underlying channel lifecycle semantics.

Haxe-authored channel tests use the same Rails owner:

```haxe
@:railsChannelTest(channels.TodosChannel)
@:railsTest("channels/todos_channel_haxe_test")
class TodosChannelHaxeTest
		extends ChannelTestCase<TodoSubscriptionParams, TodoBroadcast> {
	@:test
	public function subscribesToTheTypedStream():Void {
		stubConnection(ApplicationCableConnection.currentUser, {id: 42});
		subscribe({listId: "open"});
		assertHasStream(TodoCable.listStream("open"));
	}
}
```

A channel test has no real connection. When the channel reads a connection
identifier, set it first with `stubConnection(identifier, value)`: the
identifier token types the value, and the output is Rails' own
`stub_connection current_user: {"id" => 42}`. Without it Rails raises
`NameError` in `subscribed`.

The explicit channel metadata emits `tests TodosChannel` and is checked against
the channel's actual params/payload generics. Haxe-style `listId` is lowered to
the Rails subscription key `list_id`; `assertHasStream` emits native
`assert_has_stream`. This surface is Minitest-only until an equivalent RSpec
channel-test contract is independently verified.

## Client Subscriptions

Haxe-authored JavaScript can subscribe through a typed facade while keeping the
Rails-generated consumer module:

```haxe
import channels.TodosChannel;
import rails.action_cable.Consumer;

var consumer = Consumer.create();
var subscription = TodosChannel.client.subscribe(consumer, {listId: "open"}, {
	connected: function():Void {},
	disconnected: function():Void {},
	received: function(payload):Void {
		trace(payload.title);
	}
});
subscription.perform(TodoCable.pingAction(), {title: "client ping"});
```

The browser sends each subscription param under its Ruby name: `{listId: "open"}`
is `list_id`, which `param(TodoCable.listId())` reads. Earlier releases sent
`listId`, and the channel got null for a name with more than one word. The fields of
action data and of payloads keep their Haxe names on both sides.
`Consumer.subscribeExternal(...)` sends its params as written.

`Consumer.create()` returns a typed `Consumer` handle and lowers to
`ActionCable.createConsumer()`. It uses the global `ActionCable`. An importmap sets
no global. For an app with an importmap, let the compiled client import the module of
Rails. Add this to `build-client.hxml`:

```hxml
-D reflaxe_ruby_actioncable_import
```

and pin the module in `config/importmap.rb`:

```ruby
pin "@rails/actioncable", to: "actioncable.esm.js"
```

`bin/rails generate channel` adds the same pin. The define also works with a
JavaScript bundler that finds the npm package `@rails/actioncable`.

On JavaScript builds, the `@:railsChannel` build
macro adds `TodosChannel.client:ChannelRef<TodoSubscriptionParams,
TodoBroadcast>`. The reference derives the exact top-level Rails channel
constant and both generic contracts from the server class, so app code does not
repeat a channel string or annotate the received payload. Wrong params, wrong
callback payloads, raw channel strings, and `.client` access on a non-channel
class fail during Haxe compilation.

`ChannelRef` is an inline string abstract and the generated `client` field is
inline and browser-only. Stock Haxe JS and Genes therefore emit the native
`consumer.subscriptions.create(Object.assign({ channel: "TodosChannel" },
params), callbacks)` call, with the renamed params, without a reference wrapper or server channel class.
The field is absent from Ruby compilation, so generated `TodosChannel <
ActionCable::Channel::Base` output is unchanged. Rails apps can keep the
standard `app/javascript/channels/consumer.js` generated by Rails and pass that
typed consumer into compiled Haxe client code.

For a Rails-owned channel that has no `@:railsChannel` Haxe contract, use the
deliberate `Consumer.subscribeExternal(...)` interop seam and provide its
channel name, params type, and payload type at that boundary. The former
string-based `Consumer.subscribe(...)` remains as a deprecated compatibility
alias, but new Haxe-owned channels should use `MyChannel.client.subscribe(...)`.

Client-side channel actions use `Action<TData>` tokens:

```haxe
import rails.action_cable.Action;

typedef TodoPingPayload = {
	var title:String;
}

class TodoCable {
	public static inline function pingAction():Action<TodoPingPayload> {
		return Action.named("ping");
	}
}
```

`subscription.perform(TodoCable.pingAction(), {title: "client ping"})` lowers to
Rails' normal `subscription.perform("ping", { ... })`, but raw action strings do
not satisfy the typed default and missing payload fields fail during Haxe
compilation. Use `subscription.performUnchecked("legacy_action", rawPayload)`
only for reviewed interop with Rails channels that do not have a typed action
contract yet.

## Connection Auth And Identifiers

Rails ActionCable has two layers: the connection and the channel. Channels are
where `subscribed`, `stream_from`, `reject`, `perform`, and `broadcast` live.
Connections are where Rails apps identify the socket and accept or reject it.
RailsHx should model both layers, but keep the runtime output exactly
Rails-native.

The intended Haxe-owned connection shape is:

```haxe
package channels;

import app.auth.UserAuth;
import models.User;
import rails.action_cable.Connection;
import rails.action_cable.ConnectionIdentifier;
import rails.action_cable.ConnectionParam;
import rails.macros.CableConnectionDsl.*;

@:railsCableConnection
class ApplicationCableConnection extends Connection {
	// `identifiedBy(...)` is a compile-time lifecycle declaration, analogous to
	// Rails' `identified_by :current_user`. The typed identifier token lets
	// channels later read `currentUser()` without repeating a string key.
	static final identifiers = {
		identifiedBy(currentUser);
	};

	public static final currentUser:ConnectionIdentifier<User> = ConnectionIdentifier.named("currentUser");
	public static final token:ConnectionParam<String> = ConnectionParam.named("token");

	public function connect():Void {
		assign(currentUser, findVerifiedUser());
	}

	function findVerifiedUser():User {
		var user = UserAuth.currentFromCableCookies(this);
		if (user == null) {
			rejectUnauthorizedConnection();
		}
		return user;
	}
}
```

Generated Ruby should look like ordinary Rails:

```ruby
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private

    def find_verified_user
      user = User.find_by(id: cookies.encrypted[:user_id])
      reject_unauthorized_connection unless user
      user
    end
  end
end
```

The exact auth helper can vary by app. The important RailsHx contract is:

- `@:railsCableConnection` emits `ActionCable::Connection::Base`, not a custom
  websocket runtime.
- `static final identifiers = { identifiedBy(...); }` lowers to Rails'
  class-level `identified_by`.
- `ConnectionIdentifier<T>` carries the identifier value type. A channel that
  needs the current user can read the same token and get `User`, not `Dynamic`.
- `ConnectionParam<T>` gives common connection request params the same
  typed-token treatment as channel subscription params.
- `rejectUnauthorizedConnection()` lowers to Rails'
  `reject_unauthorized_connection`.
- Cookies, request env, Warden/Devise, and session seams should be exposed
  through typed facades where deterministic, with explicit unsafe helpers for
  application-specific auth.

Channel access should use the same token:

```haxe
@:railsChannel
class PresenceChannel extends Channel<PresenceParams, PresencePayload> {
	public function subscribed():Void {
		var user = connection(ApplicationCableConnection.currentUser);
		streamFrom(PresenceContract.userStream(user.id));
	}
}
```

This should lower to direct Rails receiver access such as `current_user`; there
should be no RailsHx runtime lookup object.

### Supported MVP

The first implementation slice should support:

- One `@:railsCableConnection` class emitted as `ActionCable::Connection::Base`.
- `static final identifiers = { identifiedBy(ConnectionIdentifier.named(...)); }`.
- `connect()` and private helper methods.
- `assign(identifier, value)` lowering to `self.current_user = value`.
- `connection(identifier)` inside channels lowering to `current_user`.
- `rejectUnauthorizedConnection()` lowering to
  `reject_unauthorized_connection`.
- Typed request-param facades for common auth reads, plus explicit unsafe
  boundaries for custom Warden/session logic.
- Rails `ActionCable::Connection::TestCase` coverage for accepted and rejected
  connections.

That connection-test coverage is Haxe-authored while Rails remains the runtime
owner:

```haxe
@:railsConnectionTest(channels.ApplicationCableConnection)
@:railsTest("channels/application_cable_connection_haxe_test")
class ApplicationCableConnectionHaxeTest extends ConnectionTestCase {
	@:test
	public function acceptsTheTypedConnection():Void {
		connectWithParam(ApplicationCableConnection.authToken, "ok");
		equal({id: 42}, connectionValue(ApplicationCableConnection.currentUser));
	}

	@:test
	public function rejectsTheTypedConnection():Void {
		assertRejectConnection(() ->
			connectWithParam(ApplicationCableConnection.authToken, "reject"));
	}
}
```

`@:railsConnectionTest` emits `tests ApplicationCable::Connection` and rejects
owners that are not `@:railsCableConnection`. `connectWithParam` accepts the
nominal `ConnectionParam<T>` token, so a wrong value type fails in Haxe, then
lowers the token to Rails' native snake-case `params:` key. `connectionValue`
uses the matching `ConnectionIdentifier<T>`, and rejected authentication emits
Rails' `assert_reject_connection` block. The surface remains Minitest-only
until RailsHx has an independently verified RSpec connection-test contract.

### Deferred Patterns

These patterns stay unsupported rather than half-supported magic. They are
not planned and no bead tracks them; file one under `haxe_ruby-5ef1` when a
real app needs a pattern:

- Multiple connection classes mounted under different Cable servers.
- Arbitrary Rack env/Warden strategy inference.
- Devise/Warden-specific helpers beyond generated DeviseHx contracts.
- Connection identifiers derived from dynamic strings.
- Per-channel authorization DSLs that hide Rails' normal `reject` semantics.
- Cross-process presence/state tracking; RailsHx should type the boundary, not
  invent an ActionCable presence runtime.

## Tests

Use the static ActionCable smoke for compiler and generated-output coverage:

```bash
npm run test:action-cable
```

The smoke compiles the server channel, syntax-checks generated Ruby, compiles
the Haxe JS client, and verifies negative Haxe typing cases for invalid payloads,
wrong param assignment, raw consumer objects, raw perform action strings, invalid
perform payloads, and missing `subscribed()`.

When Rails gems are available, the same smoke materializes a generated Rails app
and runs `ActionCable::Channel::TestCase` against the generated channel. The
runtime pass asserts subscription confirmation, typed stream subscription,
subscription rejection, unsubscribe stream cleanup, `perform :ping`
transmissions, and broadcast payloads. Local
`npm run test:action-cable` skips this runtime pass if the generated app bundle
is unavailable; `npm run test:rails-runtime` includes
`REQUIRE_RAILS=1 npm run test:action-cable` and makes missing runtime
dependencies fail closed.

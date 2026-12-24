# ActionCable Example

A Haxe-authored ActionCable channel with a typed broadcast payload.

## What It Shows

- `channels/TodosChannel.hx` emits a normal `ActionCable::Channel::Base`
  subclass that calls `stream_from`, `transmit`, `reject` and
  `stop_all_streams`.
- `TodoCable.listStream(...)` returns a `Stream<TodoBroadcast>`. The stream
  name carries the payload type, so `ActionCable.broadcast(...)` accepts only
  a `TodoBroadcast`.
- `client/TodosCableClient.hx` is the browser side. It uses the same payload
  types.
- `test_haxe/channels/*` are channel and connection tests written in Haxe.

## The Mistake It Prevents

A broadcast payload with a missing field or a field of the wrong type.

In a plain Rails app, `ActionCable.server.broadcast` sends any hash. Nothing
fails on the server. The browser code receives the bad payload.
(`npm run test:plain-rails-claims` checks the server half. No test checks the
browser half.)

Try it: in `TodosChannel.announce`, change `completed: false` to
`completed: "no"`. The compile fails:

<!-- error: payload-type -->
```text
String should be Bool
... For function argument 'payload'
```

## Run It

```bash
npm run test:action-cable
```

The smoke test compiles the example, checks the generated Ruby, and compiles
the invalid fixtures in
`scripts/ci/action-cable-smoke.js`. Each invalid fixture must fail.

To see the error yourself, make the edit above. Then use the compile command
in [`examples/README.md`](../README.md#compile-one-example) with
`-D reflaxe_ruby_rails`.

## Generated Output

The reviewed output is in `test/snapshots/m1/action_cable`:

- `app/channels/todos_channel.rb`
- `app/channels/application_cable/connection.rb`

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- `Main.hx` does not import the browser client, because it is JavaScript.
  `npm run test:examples-compile` compiles `client.TodosCableClient` on its
  own with the JavaScript target. `npm run test:action-cable` owns the
  generated JavaScript contract.
- The tests use `@:test` methods, which is the compatibility form. New tests
  should use `@:railsTests static function define()`.
- This example does not start Rails. The Rails runtime tests own that.
  [`action_cable_browser`](../action_cable_browser/README.md) runs a client and its
  channel in a browser.

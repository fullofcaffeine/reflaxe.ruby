# Turbo Streams Example

Turbo Stream renders and broadcasts with a typed target, stream name,
template and locals.

## What It Shows

- `TurboStreams.append/replace/update/...` emit ordinary
  `turbo_stream.append(...)` calls.
- `TurboStreams.broadcast*To(...)` emit ordinary
  `Turbo::StreamsChannel.broadcast_*` calls.
- `TodoStreams.listTarget()` and `TodoStreams.listStream()` are the one place
  that names the DOM target and the stream.
- `views/TodoRowView.hx` is the HHX partial that every call renders.

## The Mistake It Prevents

A locals object that does not match the declared locals type, and a stream
target or stream name written as a loose String at each call.

In a plain Rails app, a missing local raises when the partial renders. A
misspelled target id matches no element, so the page does not change and
nothing reports it.
(This is general Rails and Turbo knowledge. This repository does not test it.)

Try it: in `main`, delete `completed: false` from `appendLocals`. The compile
fails:

```text
Object requires field completed
```

Try it: change the first argument of `TurboStreams.append(...)` to `"todos"`.
The compile fails:

```text
String should be rails.turbo.StreamTarget
```

## Run It

```bash
npm run test:turbo-streams
```

The smoke test compiles the example, checks the generated Ruby, and compiles
the invalid fixtures in
`scripts/ci/turbo-streams-smoke.js`. Each invalid fixture must fail.

To see the error yourself, make the edit above. Then use the compile command
in [`examples/README.md`](../README.md#compile-one-example) with
`-D reflaxe_ruby_rails`.

## Generated Output

The reviewed output is in `test/snapshots/m1/turbo_streams`:

- `app/views/todos/_todo.html.erb`
- `app/lib/railshx/generated/main.rb`

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- Each call repeats `(Template.of(TodoRowView) : Template<TodoRowLocals>)`.
  The locals type comes from that ascription, not from `TodoRowView.render`,
  so an ascription with a different type also compiles. Bead
  `haxe_ruby-jlqg.64`.
- The `refresh*` functions return `Dynamic`, and one call passes a `Dynamic`
  locals value, which is not checked. Those lines pin compiler output. Do not
  copy them into app code. Bead `haxe_ruby-fj0j.8`.
- This example does not start Rails or a browser. `examples/todoapp_rails`
  shows Turbo Streams in a running app.

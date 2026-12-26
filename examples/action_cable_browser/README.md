# ActionCable In The Browser

A channel, its browser code, and a browser test. All three are Haxe, and they share
the types of the messages.

## What It Shows

- `src/channels/TypingChannel.hx` is the channel. It declares the params, the action
  data, and the payload.
- `src/client/RoomClient.hx` subscribes with `TypingChannel.client.subscribe(...)`.
  Haxe takes the channel name and the types from the channel.
- `src/e2e_haxe/RoomBrowserSpec.hx` is a Playwright test. It uses the same element ids
  as the view.
- `rails/` has the Rails-owned files of a small application without a database.

The browser sends the param `roomId` as `room_id`, which is the name that the channel
reads. The fields of action data and payloads keep their Haxe names on both sides.

## The ActionCable Module

The importmap pins the client of Rails:

```ruby
pin "@rails/actioncable", to: "actioncable.esm.js"
```

`-D reflaxe_ruby_actioncable_import` in `build-client.hxml` makes the compiled
client import that module. Without the define, `Consumer.create()` uses a global
`ActionCable`, which an importmap does not set.

## Run It

```bash
npm run test:action-cable-browser
```

The command compiles the application into `test/.generated/action_cable_browser`,
starts it on a free port, and runs the browser test in Chromium. It uses the gems of
the todoapp. Install the browser one time with `npx playwright install chromium`.

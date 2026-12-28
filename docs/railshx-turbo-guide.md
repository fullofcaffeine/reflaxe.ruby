# RailsHx Turbo Guide

RailsHx Turbo support is a typed Haxe facade over Rails-native Hotwire/Turbo
behavior. Haxe authors write checked browser code; Rails still serves normal
importmap assets and Turbo still owns navigation, form submission, frames, and
streams.

## Haxe-Authored Client Philosophy

RailsHx client code should be more ergonomic than hand-written JavaScript or
TypeScript while staying transparent to Rails. The goal is not a parallel Turbo
runtime. The goal is typed authoring for ordinary Turbo behavior:

- Put behavior hooks, DOM ids, data attributes, storage keys, stream targets,
  and selectors behind shared Haxe constants/abstracts that HHX, Haxe JS, and
  Playwright can all consume.
- Prefer typed Turbo event/detail helpers over raw `CustomEvent` casts.
- Prefer small typed behavior helpers for common lifecycle binding, submit
  tracking, stream rendering, frame updates, and fetch-header mutation.
- Keep `js.Syntax.code(...)` at the narrow browser/Turbo boundary when Haxe std
  lacks a typed DOM shape; do not spread raw JS snippets through app code.
- Generated Rails apps should default to the Genes-backed client lane for
  readable ES module output and typed `@:async`/`@:await` authoring, while
  plain Haxe JS remains the minimal fallback.

PhoenixHx uses this architecture for LiveView clients: app-local
`build-client.hxml`, `-lib genes`, typed hook registries shared with templates,
and framework-owned runtime boot. RailsHx should adapt that pattern to
Turbo/importmap rather than copying Phoenix hook APIs directly.

For the broader backend-plus-frontend contract direction, including shared
ActionCable payloads, Turbo Stream targets, HHX partial locals, generated
subscription helpers, and Playwright hooks, see
[RailsHx Full-Stack Hotwire Design](railshx-full-stack-hotwire-design.md).
The todoapp chat room is the first concrete slice of that pattern:
`shared/ChatRoomHooks.hx` uses `@:hotwireHooks` to generate browser-safe
`streamName()`, `targetId()`, `targetSelector()`, and `readySelector()`
accessors from explicit typed declarations. Playwright export tools and
Haxe-authored specs can consume those helpers without importing server models
or views. `shared/ChatRoomContract.hx` adds the server-only
`@:hotwireContract` declaration; its single typed row declaration generates
`StreamName<TLocals>`, `StreamTarget`, and `Template<TLocals>` accessors while
the domain-to-locals mapper stays explicit. The owning HHX view declares the
same `TodoHooks.chatListId` token through `@:railsDomTargets(...)`, so removing
the static receiver fails compilation. For a target in Rails-owned ERB, use
`StreamTarget.existing("todos/legacy_panel", TodoHooks.chatListId)`; it checks
that one existing template and exact static id at compile time.

## Client Events

Use `rails.turbo.Turbo` from Haxe-authored JavaScript:

```haxe
import rails.turbo.Turbo;
import rails.turbo.TurboVisitAction;

class Client {
	static function main():Void {
		Turbo.onBeforeVisit(function(event) {
			var url:Null<String> = event.detail.url;
			if (url != null && url.indexOf("/admin") == 0) {
				event.preventDefault();
			}
		});

		Turbo.visit("/todos", {
			action: TurboVisitAction.Replace,
			frame: "todos"
		});
	}
}
```

This keeps event names and visit actions out of app-level string literals.
Editors should complete `Turbo.onBeforeVisit`, `Turbo.visit`, and
`TurboVisitAction.Replace`.

## Form And Fetch Hooks

Turbo submit and fetch events expose typed structural detail objects:

```haxe
Turbo.onSubmitEnd(function(event) {
	var ok:Null<Bool> = event.detail.success;
	var form = event.detail.formSubmission == null
		? null
		: event.detail.formSubmission.formElement;
});

Turbo.onBeforeFetchRequest(function(event) {
	Turbo.addFetchRequestHeader(event, "X-RailsHx", "typed");
});
```

`Turbo.addFetchRequestHeader(...)` adds one header. For other changes, the
details have the types of Turbo 8.0.23:

```haxe
Turbo.onBeforeFetchRequest(function(event) {
	var options = event.detail.fetchOptions; // TurboFetchOptions
	options.headers["X-Client"] = "todoapp";
	options.credentials = RequestCredentials.INCLUDE;
	trace(event.detail.url.pathname); // Turbo gives a URL object here
});

Turbo.onBeforeFetchResponse(function(event) {
	var response = event.detail.fetchResponse; // TurboFetchResponse
	if (response.serverError) {
		response.responseHTML.then(html -> trace(response.statusCode, html));
	}
});
```

- `fetchOptions` holds what Turbo gives to `fetch`. `body` is a
  `TurboRequestBody`: `append`, `set`, `has` and `delete` work for each form, and
  `formData()` or `searchParams()` gives the exact object or null.
- `fetchResponse` has `response` (the browser `Response`), `succeeded`, `failed`,
  `clientError`, `serverError`, `redirected`, `statusCode`, `contentType`,
  `isHTML`, `location`, `responseText`, `responseHTML` and `header(name)`.
- At `turbo:submit-end`, a request that got no answer has `error` and no
  `fetchResponse`.

Earlier releases gave `fetchOptions` and `fetchResponse` the type `Dynamic`. An
unknown field, or a conversion to another type, still compiles with a deprecation
warning. `-D reflaxe_ruby_strict_types` makes it an error
([Strict Types For App Code](strict-types.md)).

For common composer-style behavior, use the higher-level Hotwire helper instead
of wiring keydown listeners in every app:

```haxe
import rails.hotwire.TextAreaComposer;

TextAreaComposer.bindEnterSubmit(form);
TextAreaComposer.clear(form);
```

`bindEnterSubmit` preserves the normal Hotwire path by calling
`requestSubmit`: browser validation, Rails CSRF, Turbo form submission, and
`turbo:submit-*` events all still run. See
[RailsHx Haxe-Level Hotwire Layer](railshx-hotwire-haxe-layer-design.md) for the
package split between `rails.turbo`, `rails.dom`, and `rails.hotwire`.

## Frames And Streams

Frames stay normal `<turbo-frame>` elements in generated Rails output. In HHX,
author them with the typed RailsHx tag:

```haxe
<turbo_frame id=${TodoHooks.userFrameId} class="user-management-frame">
	<div>Frame placeholder</div>
</turbo_frame>
```

The todoapp demonstrates the full standard Hotwire flow: a typed
`data-turbo-frame=${TodoHooks.userFrameId}` link points at `/users`, and the
users page returns the matching `<turbo_frame>` so Turbo extracts it into the
current page. RailsHx adds typed ids and route helpers; Turbo still owns the
navigation.

RailsHx also provides typed client helpers for common frame attributes:

```haxe
import rails.turbo.TurboFrameLoading;
import rails.turbo.TurboFrameTarget;

var frame = Turbo.frameById("todos");
if (frame != null) {
	Turbo.setFrameLoading(frame, TurboFrameLoading.Lazy);
	Turbo.setFrameTarget(frame, TurboFrameTarget.Top);
	Turbo.setFrameSrc(frame, "/todos");
	Turbo.reloadFrame(frame);
}
```

Client-side stream rendering uses Turbo's own runtime:

```haxe
import rails.turbo.TurboStreamAction;

Turbo.renderStreamMessage(
	Turbo.stream(TurboStreamAction.Append, "todos", "<div>Typed</div>")
);
```

The stream helper is intentionally low-level: the `template` argument should
already be trusted/generated HTML.

## Server-Side Streams

Server-side streams use `rails.turbo.TurboStreams`. The Haxe API checks targets,
stream names, typed partial refs, and locals; the compiler emits normal Rails
helpers:

```haxe
import rails.action_view.Template;
import rails.turbo.StreamName;
import rails.turbo.StreamTarget;
import rails.turbo.TurboRefreshMethod;
import rails.turbo.TurboRefreshScroll;
import rails.turbo.TurboRequestId;
import rails.turbo.TurboStreams;

typedef TodoRowLocals = {
	var domId:String;
	var title:String;
	var completed:Bool;
}

class TodoStreams {
	public static inline function listTarget():StreamTarget {
		return StreamTarget.named("todos");
	}

	public static inline function listStream():StreamName<TodoRowLocals> {
		return StreamName.named("todos");
	}
}

var locals:TodoRowLocals = {
	domId: "todo_1",
	title: "Ship typed streams",
	completed: false
};

TurboStreams.append(TodoStreams.listTarget(), Template.of(TodoRowView), locals);
TurboStreams.before(TodoStreams.listTarget(), Template.of(TodoRowView), locals);
TurboStreams.after(TodoStreams.listTarget(), Template.of(TodoRowView), locals);

TurboStreams.broadcastAppendTo(TodoStreams.listStream(), TodoStreams.listTarget(),
	Template.of(TodoRowView), locals);
TurboStreams.broadcastReplaceTo(TodoStreams.listStream(), TodoStreams.listTarget(),
	Template.of(TodoRowView), locals);
TurboStreams.broadcastAppendLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(),
	Template.of(TodoRowView), locals);
TurboStreams.broadcastReplaceLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(),
	Template.of(TodoRowView), locals);

var refreshAction = TurboStreams.refresh();
TurboStreams.broadcastRefreshTo(TodoStreams.listStream());

var originatingRequest = TurboRequestId.named("request-123");
var correlatedRefresh = TurboStreams.refresh(originatingRequest);
TurboStreams.broadcastRefreshTo(TodoStreams.listStream(), originatingRequest);

var morphRefresh = TurboStreams.refresh({
	method: Morph,
	scroll: Preserve
});
TurboStreams.broadcastRefreshTo(TodoStreams.listStream(), {
	requestId: originatingRequest,
	method: Morph,
	scroll: Preserve
});
TurboStreams.broadcastRefreshLaterTo(TodoStreams.listStream(), {
	requestId: originatingRequest,
	method: Morph,
	scroll: Preserve
});
```

Generated Ruby stays Rails-shaped:

```ruby
turbo_stream.append("todos", partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})
turbo_stream.before("todos", partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})
turbo_stream.after("todos", partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})

Turbo::StreamsChannel.broadcast_append_to("todos", target: "todos",
  partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})
Turbo::StreamsChannel.broadcast_replace_to("todos", target: "todos",
  partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})
Turbo::StreamsChannel.broadcast_append_later_to("todos", target: "todos",
  partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})
Turbo::StreamsChannel.broadcast_replace_later_to("todos", target: "todos",
  partial: "todos/todo",
  locals: {completed: locals["completed"], dom_id: locals["domId"], title: locals["title"]})

turbo_stream.refresh()
Turbo::StreamsChannel.broadcast_refresh_to("todos")

turbo_stream.refresh(request_id: "request-123")
Turbo::StreamsChannel.broadcast_refresh_to("todos", request_id: "request-123")

turbo_stream.refresh(method: "morph", scroll: "preserve")
Turbo::StreamsChannel.broadcast_refresh_to("todos",
  request_id: "request-123", method: "morph", scroll: "preserve")
Turbo::StreamsChannel.broadcast_refresh_later_to("todos",
  request_id: "request-123", method: "morph", scroll: "preserve")
```

Use typed target/stream constants for app-level names. Plain strings do not
implicitly satisfy server-side stream APIs; use `StreamTarget.named(...)` and
`StreamName.named(...)` at the boundary, then pass the typed constants through
the app. Use `Template.of(ViewClass)` for RailsHx-owned HHX partials: it
[carries the locals type](railshx-typed-views.md#template-references-carry-the-locals-type)
that the view declares. Use `Template.existing("path") : Template<TLocals>` for
Rails-owned ERB partials, where the caller names the locals type.
The typed action set covers `append`, `prepend`, `before`, `after`, `replace`,
`update`, `remove`, and the matching synchronous `broadcast*To` helpers. The
six render-bearing actions also provide typed `broadcast*LaterTo` forms that
enqueue `Turbo::Streams::ActionBroadcastJob`. There is intentionally no
`broadcastRemoveLaterTo`: turbo-rails 2.0.23 exposes no named delayed-remove
convenience method, and removal has no partial to render later.
`refresh()`, `broadcastRefreshTo(stream)`, and
`broadcastRefreshLaterTo(stream)` are intentionally targetless: refreshing
asks each receiving Turbo session to reload its current page, so it has a typed
stream but no DOM target, template, or locals payload.

All three refresh helpers accept closed `TurboRefreshOptions` object literals:

- `method` is `TurboRefreshMethod.Replace` or `.Morph`;
- `scroll` is `TurboRefreshScroll.Reset` or `.Preserve`;
- `requestId` is an optional `TurboRequestId`.

The method and scroll values directly model Turbo's documented
[`refresh` stream attributes](https://turbo.hotwired.dev/reference/streams#refresh).
Use morph plus preserve when a page refresh should retain compatible DOM and
scroll state; replace plus reset are Turbo's ordinary defaults. Plain strings
do not satisfy either closed value type, and the compiler does not expose an
arbitrary attributes hash.

Turbo assigns
`X-Turbo-Request-Id` values to browser requests and remembers recent IDs. When
the server echoes that value as the refresh stream's `request-id`, the browser
that initiated the request can ignore its own broadcast instead of refreshing
twice. This is the correlation behavior behind Turbo's documented
[`request-id` refresh attribute](https://turbo.hotwired.dev/reference/streams#refresh).
The no-argument calls remain the normal synchronous form and preserve
turbo-rails' ambient `Turbo.current_request_id` default. Use
`TurboRequestId.named(...)` only when code deliberately carries an explicit
correlation value. Passing a `TurboRequestId` directly remains a
source-compatible shorthand for `{requestId: value}`.

`broadcastRefreshLaterTo(...)` maps directly to turbo-rails'
`broadcast_refresh_later_to`. Turbo automatically debounces repeated calls for
the same stream and request ID, serializes the final refresh tag, and enqueues
`Turbo::Streams::BroadcastStreamJob`; RailsHx does not add its own scheduler or
runtime wrapper. The six delayed render helpers map directly to turbo-rails'
`broadcast_*_later_to` methods and enqueue `Turbo::Streams::ActionBroadcastJob`,
which renders the typed partial and broadcasts the resulting stream action.
Model callback macros remain a separate follow-up (`haxe_ruby-5ef1.6`) because
they add transaction and model-lifecycle ordering rather than another call shape.
Pass locals as object literals or typed anonymous-object/typedef values. In both
cases the compiler emits a Rails `locals: {snake_case: ...}` hash. Values typed
as `Dynamic` are treated as explicit Ruby/Rails-owned runtime hashes and are
passed through unchanged.

The stream actions (`append`, `prepend`, `before`, `after`, `replace`,
`update`, `remove`, `refresh`) return an opaque `rails.turbo.TurboStream`: the
`<turbo-stream>` markup that turbo-rails builds. A controller sends one action
or an array of them with `render({turboStream: ...})`, whose field type
`TurboStreamBody` accepts exactly those two shapes:

```haxe
format.turboStream(function() {
	render({
		turboStream: [
			TurboStreams.replace(StreamTarget.named(TodoHooks.todoListId), Template.of(TodoListView), {todos: todos}),
			TurboStreams.remove(StreamTarget.named("flash"))
		]
	});
});
```

The Ruby is `render(turbo_stream: [turbo_stream.replace(...), turbo_stream.remove("flash")])`.
Earlier releases typed these actions and the render field as `Dynamic`, so
hand-written markup compiled and Rails sent it unescaped. The explicit form of
that raw render is `TurboStream.unchecked(markup)`; see the
[escape-hatch audit](railshx-escape-hatch-security-audit.md). Two forms of
earlier releases still compile in major 1, each with a deprecation warning:
a markup `String` in `render({turboStream: ...})`, and a `TurboStream` action
used as a `String` (turbo-rails returns an `ActiveSupport::SafeBuffer`).
`-D reflaxe_ruby_strict_turbo_streams` makes both compile errors.

## Page Refreshes From A Model

A page can show each change of its records without code in the controller. Put
`@:broadcastsRefreshes` on the association that leads to the record of the page:

<!-- source: test/fixtures/rails_model_broadcasts/src_haxe/models/Card.hx -->
```haxe
@:belongsTo({optional: true})
@:broadcastsRefreshes
public var board:BelongsTo<Board>;
```

The page listens to the stream of the same record:

<!-- source: test/fixtures/rails_model_broadcasts/src_haxe/views/BoardView.hx -->
```haxe
<turbo_stream_from stream=${StreamName.record(locals.board)} />
```

RailsHx writes the two lines that a Rails developer writes:

```ruby
broadcasts_refreshes_to :board
```

```erb
<%= turbo_stream_from board.to_gid_param() %>
```

After each commit of a card, Turbo loads the open board pages again.
`StreamName.record(board)` is the name that `turbo_stream_from @board` uses, so a
Ruby view and a Haxe model share the stream. The record must be saved.

The place of `@:broadcastsRefreshes` names the stream:

| Place | Ruby | Stream |
| --- | --- | --- |
| `@:belongsTo` or `@:hasOne` | `broadcasts_refreshes_to :board` | the other record |
| a method that returns a `StreamName` | `broadcasts_refreshes_to :board_comments` | the returned name; nothing is sent for `null` |
| the model | `broadcasts_refreshes` | changes: the record; new records: the plural model name, such as `StreamName.named("notices")` |

Use a method when the record of the page is further away, or when the page has a
stream for one part:

<!-- source: test/fixtures/rails_model_broadcasts/src_haxe/models/Comment.hx -->
```haxe
@:broadcastsRefreshes
function boardComments():Null<StreamName<Board>> {
	var board = card.board;
	return board == null ? null : StreamName.recordPart(board, "comments");
}
```

The app needs the `turbo-rails` gem, which `rails new` adds, and Active Job. To
keep the scroll position and to change only the parts of the page that differ,
add `<% turbo_refreshes_with method: :morph, scroll: :preserve %>` to the ERB
layout, before its `<%= yield :head %>`. An HHX layout or view writes the two
`<meta>` tags itself:

<!-- source: examples/todoapp_rails/src/views/TodoIndexView.hx -->
```haxe
<meta name="turbo-refresh-method" content="morph" />
<meta name="turbo-refresh-scroll" content="preserve" />
```

A refresh also renders the forms of the page again and removes text that the user
has not sent. Set `data-turbo-permanent` on a form when the user starts to type,
and remove it when the form is sent, because the answer can be the same form with
its errors.
The todoapp does this in `client/TodoClient.hx`, and its browser test checks it.

## Rails Workflow

In RailsHx apps, Haxe-authored JS compiles into importmap-friendly assets under
`app/javascript/railshx`:

```bash
bundle exec rake hxruby:compile:client
bundle exec rake hxruby:watch:client
```

The default RailsHx starter and the todoapp sample wire this through
`build-client.hxml` with Genes:

```hxml
-lib railshx.client
-lib genes
-D js-es=6
--macro genes.Generator.use()
--macro addMetadata('@:genes.disableNativeAccessors', 'haxe.Exception')
-D js-unflatten
```

Genes keeps Haxe-authored client code in readable ES modules, which fits Rails'
importmap/Propshaft defaults better than a single flattened JavaScript blob. The
entry asset is still imported from `app/javascript/application.js` alongside
`@hotwired/turbo-rails`, while relative module imports stay inside
`app/javascript/railshx/**`.

This remains a Haxe `-js` build for typing, JS externs, macros, and DCE, but
Genes registers Haxe's custom JavaScript generator and replaces the stock final
emitter. It does not participate in the Reflaxe.Ruby server compile. The full
architecture, stock-emitter alternative, packaging boundary, and tradeoffs are
documented in [RailsHx Client JavaScript And Genes](railshx-client-javascript.md).

RailsHx rake tasks set `HXRUBY_GEM_ROOT` before invoking Haxe so generated apps
can resolve vendored Genes source and `railshx.client` typed browser helpers
shipped with the `hxruby` package. After client compilation,
`hxruby:compile:client` rewrites Genes' relative
`./module.js` imports to bare `railshx/module` importmap specifiers; this keeps
Rails asset digests from breaking nested module imports in development or
production. Direct manual `haxe build-client.hxml` runs should either happen
through those rake tasks or run the same rewrite step.

## Async/Await

Use `reflaxe.js.Async` for typed native async browser code:

```haxe
import js.html.Element;
import reflaxe.js.Async;

class TodoClient {
  @:async
  static function hideAfterDelay(element:Element):Void {
    @:await Async.delay(2200);
    element.setAttribute("hidden", "hidden");
  }
}
```

`@:async` is standard Haxe metadata consumed by Genes when it emits the ES
module. `@:await expr` is parser-valid Haxe expression metadata that RailsHx
desugars to the typed `await(expr)` helper, which then lowers to native
JavaScript `await`. The generated JavaScript is ordinary browser code:

```js
static async hideAfterDelay(element) {
  await Async.delay(2200);
  element.setAttribute("hidden", "hidden");
}
```

Inline callbacks can use `Async.async(() -> { ... })` when a callback expression
itself needs to become an async function. Prefer method-level `@:async` for
named behavior because it gives better stack traces and clearer generated JS.
The classic `await(promise)` helper remains supported and is useful when extra
parentheses make a complex expression clearer; prefer `@:await promise` for
straight-line RailsHx client code because it reads closer to JavaScript/TypeScript.

## Tests

Use the static Turbo smoke for typed API coverage:

```bash
npm run test:turbo
npm run test:turbo-streams
```

The Turbo Streams smoke always owns generated shape and negative Haxe typing.
With `REQUIRE_RAILS=1`, it also executes the generated methods against the
verified Rails/Turbo bundle. It asserts targetless refresh tags and broadcasts,
refresh debounce behavior, all six delayed render job argument contracts, and
the six delivered Turbo Stream actions:

```bash
REQUIRE_RAILS=1 npm run test:turbo-streams
```

Use the real-browser todoapp sentinel for Rails/importmap/Turbo integration:

```bash
npm run test:todoapp-playwright
```

`npm test` includes the Turbo and Turbo Streams smokes. The canonical
`test:rails-runtime` lane sets `REQUIRE_RAILS=1`, so hosted CI cannot silently
skip the refresh or delayed-render runtime proof. Browser and Rails runtime
lanes remain separate because they own different behavior.

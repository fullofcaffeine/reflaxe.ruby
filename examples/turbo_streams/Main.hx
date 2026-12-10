import rails.action_view.Template;
import rails.turbo.StreamName;
import rails.turbo.StreamTarget;
import rails.turbo.TurboRefreshMethod;
import rails.turbo.TurboRefreshScroll;
import rails.turbo.TurboRequestId;
import rails.turbo.TurboStream;
import rails.turbo.TurboStreams;
import views.TodoRowView;
import views.TodoRowView.TodoRowLocals;

// Rails example: Turbo Stream renders and broadcasts.
//
// Demonstrates: `TurboStreams.*` calls that emit ordinary
// `turbo_stream.append(...)` and `Turbo::StreamsChannel.broadcast_*` Ruby.
// Mistake prevented: a locals object that does not match the declared locals
// type, and a stream target or stream name written as a loose String.
// In plain Rails (general knowledge): a missing local raises when the partial
// renders, and a misspelled target id matches no element, so the page does
// not change and nothing reports it.
// Try it: delete `completed: false` from `appendLocals` in `main`
// -> Object requires field completed
// Try it: change the first argument of `TurboStreams.append(...)` to `"todos"`
// -> String should be rails.turbo.StreamTarget
// Negative fixtures: `scripts/ci/turbo-streams-smoke.js` (`invalidLocals`,
// `invalidTarget`, `invalidDelayedLocals`, `invalidDelayedStream`,
// `invalidDelayedTarget`, `invalidDelayedTemplate`, `InvalidActionAsStringMain`,
// `InvalidStringAsActionMain`).
// Each call repeats `(Template.of(TodoRowView) : Template<TodoRowLocals>)`.
// `Template.of` already carries the locals type of `TodoRowView.render`
// (`haxe_ruby-jlqg.64`), so the ascription is redundant and a mismatched one
// fails to compile. Removing it is tracked in `haxe_ruby-5ef1.26`.
// Stream actions (`append`, `replace`, `remove`, `refresh`, ...) return an
// opaque `TurboStream`: `render({turboStream: ...})` takes one or an array.
// Try it: change the return type of `refreshTag` to `String`
// -> Warning : (WDeprecated) A TurboStream action is not a String (an error
//    with -D reflaxe_ruby_strict_turbo_streams)
// Limit: `dynamicLocals` below is a `Dynamic` value, which Haxe lets through
// any locals type unchecked.
class TodoStreams {
	// Demonstrates: central typed stream targets instead of repeating app-level
	// string literals. `StreamTarget.named(...)` is an explicit boundary: the
	// value still lowers to Rails' normal DOM target name, but plain strings do
	// not satisfy TurboStreams APIs elsewhere.
	public static inline function listTarget():StreamTarget {
		return StreamTarget.named("todos");
	}

	// Demonstrates: a stream name carrying the payload/locals shape used by
	// broadcasts. Passing a locals object without `completed` will fail in Haxe.
	public static inline function listStream():StreamName<TodoRowLocals> {
		return StreamName.named("todos");
	}
}

class Main {
	public static function refreshTag():TurboStream {
		return TurboStreams.refresh();
	}

	public static function refreshTagForRequest():TurboStream {
		return TurboStreams.refresh(TurboRequestId.named("request-123"));
	}

	public static function refreshTagWithDisplayOptions():TurboStream {
		return TurboStreams.refresh({method: Morph, scroll: Preserve});
	}

	public static function broadcastRefresh():Void {
		TurboStreams.broadcastRefreshTo(TodoStreams.listStream());
	}

	public static function broadcastRefreshForRequest():Void {
		TurboStreams.broadcastRefreshTo(TodoStreams.listStream(), TurboRequestId.named("request-123"));
	}

	public static function broadcastRefreshWithOptions():Void {
		TurboStreams.broadcastRefreshTo(TodoStreams.listStream(), {
			requestId: TurboRequestId.named("request-123"),
			method: Morph,
			scroll: Preserve
		});
	}

	public static function broadcastRefreshLater():Void {
		TurboStreams.broadcastRefreshLaterTo(TodoStreams.listStream());
	}

	public static function broadcastRefreshLaterWithOptions():Void {
		TurboStreams.broadcastRefreshLaterTo(TodoStreams.listStream(), {
			requestId: TurboRequestId.named("request-123"),
			method: Morph,
			scroll: Preserve
		});
	}

	public static function broadcastRenderActionsLater(appendLocals:TodoRowLocals, replaceLocals:TodoRowLocals):Void {
		TurboStreams.broadcastAppendLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			appendLocals);
		TurboStreams.broadcastPrependLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			appendLocals);
		TurboStreams.broadcastBeforeLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			appendLocals);
		TurboStreams.broadcastAfterLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			appendLocals);
		TurboStreams.broadcastReplaceLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			replaceLocals);
		TurboStreams.broadcastUpdateLaterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			replaceLocals);
	}

	static function main():Void {
		var appendLocals:TodoRowLocals = {
			domId: "todo_1",
			title: "Ship typed Turbo Streams",
			completed: false
		};
		var replaceLocals:TodoRowLocals = {
			domId: "todo_1",
			title: "Ship typed Turbo Streams, but polished",
			completed: true
		};
		var dynamicLocals:Dynamic = appendLocals;

		// Demonstrates: Rails view/controller-context stream rendering. The output
		// is `turbo_stream.append(...)`, not a RailsHx runtime helper. Prebuilt
		// typed locals values are projected into snake_case Rails locals hashes.
		TurboStreams.append(TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), appendLocals);

		// Demonstrates: same typed partial/locals contract for another Rails
		// stream action.
		TurboStreams.replace(TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), replaceLocals);

		// Demonstrates: inline object literals still lower directly to Rails
		// snake_case locals without needing an intermediate value.
		TurboStreams.update(TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), {
			domId: "todo_2",
			title: "Inline locals still work",
			completed: false
		});

		// Compiler fixture: a `Dynamic` locals value passes through with no
		// check. This call pins that output. Do not copy it into app code.
		TurboStreams.prepend(TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), dynamicLocals);

		// Demonstrates: positional insert actions map to normal
		// `turbo_stream.before/after(...)` helpers.
		TurboStreams.before(TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), {
			domId: "todo_before",
			title: "Inserted before the list",
			completed: false
		});
		TurboStreams.after(TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), {
			domId: "todo_after",
			title: "Inserted after the list",
			completed: false
		});

		// Demonstrates: remove only needs the typed DOM target.
		TurboStreams.remove(TodoStreams.listTarget());

		// Demonstrates: Turbo refresh is intentionally targetless because it asks
		// the receiving session to refresh its current page.
		refreshTag();

		// Demonstrates: an explicit request ID is a typed correlation token, not
		// a casual string. Turbo uses it to keep the browser that initiated a
		// request from processing its own refresh broadcast a second time.
		refreshTagForRequest();

		// Demonstrates: refresh display behavior is a closed typed object, so
		// completion offers only replace/morph and reset/preserve values.
		refreshTagWithDisplayOptions();

		// Demonstrates: server-side broadcast lowering to the Rails Turbo channel
		// helper while preserving the same typed target/template/locals contract.
		TurboStreams.broadcastAppendTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), appendLocals);
		TurboStreams.broadcastPrependTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), appendLocals);
		TurboStreams.broadcastBeforeTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), appendLocals);
		TurboStreams.broadcastAfterTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), appendLocals);
		TurboStreams.broadcastReplaceTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>),
			replaceLocals);
		TurboStreams.broadcastUpdateTo(TodoStreams.listStream(), TodoStreams.listTarget(), (Template.of(TodoRowView) : Template<TodoRowLocals>), replaceLocals);
		TurboStreams.broadcastRemoveTo(TodoStreams.listStream(), TodoStreams.listTarget());

		// Demonstrates: delayed render broadcasts retain the same typed
		// stream/target/template/locals relationship. Rails performs the partial
		// render later through Turbo::Streams::ActionBroadcastJob.
		broadcastRenderActionsLater(appendLocals, replaceLocals);

		// Demonstrates: the stream is still typed even though a page refresh has
		// no DOM target or partial/locals payload.
		broadcastRefresh();

		// Demonstrates: synchronous broadcasts can echo the initiating Turbo
		// request ID while preserving the same typed stream-name contract.
		broadcastRefreshForRequest();

		// Demonstrates: request correlation and display behavior compose in one
		// typed options literal and still emit ordinary Turbo stream attributes.
		broadcastRefreshWithOptions();

		// Demonstrates: delayed refreshes keep the same typed stream and options
		// while turbo-rails owns ActiveJob enqueueing and automatic debouncing.
		broadcastRefreshLater();
		broadcastRefreshLaterWithOptions();
	}
}

package views;

import models.ChatMessage;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.ChatRoomContract;
import shared.TodoHooks;

// New messages arrive in the `<ul>`. Try it: change its id to
// "railshx-chat-lst". Haxe stops with `@:railsDomTargets could not find static
// id="railshx-chat-list"`. In Rails the Turbo Stream finds no target and does nothing.
@:railsTemplate("todos/_chat_panel")
@:railsDomTargets(TodoHooks.chatListId)
class ChatPanelView {
	public static function render(messages:Array<ChatMessage>):HtmlNode {
		return <section id=${TodoHooks.chatPanelId} class="card chat-panel" aria-label="RailsHx typed chatroom">
			<div class="chat-panel-header">
				<div class="chat-panel-kicker">
					<span class="eyebrow">Typed Turbo room</span>
					<turbo_stream_from stream=${ChatRoomContract.streamName()} />
				</div>
				<h2>Ship room</h2>
				<p>
					This is a Rails-native chat slice: Haxe owns the model, migration,
					controller, params, route, HHX, and client hooks; Rails receives
					ordinary ActiveRecord, ActionView, and Turbo Stream artifacts.
				</p>
			</div>

			<ul id=${TodoHooks.chatListId} class=${TodoHooks.chatListClass}>
				<for ${message in messages}>
					<partial template=${ChatRoomContract.rowTemplate()} locals=${ChatRoomContract.messageLocals(message)} />
				</for>
			</ul>

			<if ${messages.length == 0}>
				<div class="empty-state">No room notes yet. The standup is suspiciously quiet.</div>
			</if>

			<form_with url=${Routes.chatMessagesPath()} scope=${ChatMessage.railsParamKey} local class=${TodoHooks.chatFormClass}>
				<div>
					<field_label name=${ChatMessage.f.body}>Add a typed room note</field_label>
					<text_area name=${ChatMessage.f.body} placeholder="Share what changed, what blocked, or what shipped" rows=${3} required />
				</div>
				<submit type="submit">Post note</submit>
			</form_with>
		</section>;
	}
}

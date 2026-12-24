package views;

import models.ChatMessage;
import rails.action_view.HtmlNode;
import shared.TodoHooks;

// Try it: change `user.name` to `user.nmae`. Haxe stops with
// `models.User has no field nmae`. Rails raises `NoMethodError` when it renders
// the row, and for a broadcast that is in the request of the author.
@:railsTemplate("todos/_chat_message")
class ChatMessageView {
	public static function render(message:ChatMessage):HtmlNode {
		return <li class=${TodoHooks.chatMessageClass}>
			<span class="avatar">#</span>
			<div>
				<strong>${message.user.name}</strong>
				<p>${message.body}</p>
			</div>
		</li>;
	}
}

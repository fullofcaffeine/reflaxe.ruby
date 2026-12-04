package views;

import models.ChatMessage;
import rails.action_view.HtmlNode;
import shared.TodoHooks;

typedef ChatMessageLocals = {
	var message:ChatMessage;
}

// Typed chat message partial.
//
// Demonstrates: the Rails-native Hotwire path for realtime rows. The same HHX
// partial renders initial page state and server-side Turbo Stream broadcasts,
// so no Haxe JS string template can drift from Rails-rendered HTML.
// Type safety: `ChatMessageLocals` carries a real `ChatMessage`, and stream
// broadcasts use `shared.ChatRoomContract` to provide that local before the
// compiler emits Rails code.
// IntelliSense: editors should complete `locals.message.body`,
// `locals.message.userId`, and chat room contract helpers.
// Ruby/Rails output: normal `_chat_message.html.erb` rendered by ActionView and
// `Turbo::StreamsChannel.broadcast_prepend_to`.
//
// Known limit: the row shows `User <id>`, not the author's name.
// `locals.message.user.name` does not compile today
// ("rails.BelongsTo<models.User> has no field name") because typed association
// traversal is not implemented yet.
@:railsTemplate("todos/_chat_message")
@:railsTemplateAst("render")
class ChatMessageView {
	public static function render(locals:ChatMessageLocals):HtmlNode {
		return <li class=${TodoHooks.chatMessageClass} data-railshx-chat-message-key=${locals.message.id}>
			<span class="avatar">#</span>
			<div>
				<strong>User ${locals.message.userId}</strong>
				<p>${locals.message.body}</p>
			</div>
		</li>;
	}
}

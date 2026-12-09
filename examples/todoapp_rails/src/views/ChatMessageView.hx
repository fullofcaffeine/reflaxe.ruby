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
// Association traversal: `message.user` is the `@:belongsTo` reader of
// `ChatMessage`. Its type is `User`, so `locals.message.user.name` is checked
// against the `User` columns and emits the plain Rails call
// `message.user.name`. `ChatMessage.latest()` preloads the users with
// `includes(ChatMessage.a.user)`, so the page makes one users query, not one
// per row.
// Try it: change `user.name` below to `user.nmae` and recompile. Haxe fails
// with `models.User has no field nmae`. In plain Rails the row raises
// `NoMethodError` when it renders, which for a broadcast is inside the
// request that posted the message.
// IntelliSense: editors should complete `locals.message.body`,
// `locals.message.user.name`, and chat room contract helpers.
// Ruby/Rails output: normal `_chat_message.html.erb` rendered by ActionView and
// `Turbo::StreamsChannel.broadcast_prepend_to`.
@:railsTemplate("todos/_chat_message")
@:railsTemplateAst("render")
class ChatMessageView {
	public static function render(locals:ChatMessageLocals):HtmlNode {
		return <li class=${TodoHooks.chatMessageClass} data-railshx-chat-message-key=${locals.message.id}>
			<span class="avatar">#</span>
			<div>
				<strong>${locals.message.user.name}</strong>
				<p>${locals.message.body}</p>
			</div>
		</li>;
	}
}

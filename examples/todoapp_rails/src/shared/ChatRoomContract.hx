package shared;

import models.ChatMessage;
import rails.action_view.Template;
import rails.turbo.StreamTarget;
import shared.ChatRoomHooks;
import views.ChatMessageView;

typedef ChatMessageLocals = {
	var message:ChatMessage;
}

/**
	The stream, the target and the row of the chat room, for the server side.

	Try it: return `{msg: message}` from `messageLocals`. Haxe stops with "Object
	requires field message". Rails raises in the broadcast, far from this line.
**/
@:hotwireContract
class ChatRoomContract {
	static final stream = ChatRoomHooks.streamName();
	static final target = ChatRoomHooks.targetId();
	static final row:Template<ChatMessageLocals> = Template.of(ChatMessageView);

	public static inline function panelTarget():StreamTarget {
		return StreamTarget.named(ChatRoomHooks.panelId);
	}

	public static inline function messageLocals(message:ChatMessage):ChatMessageLocals {
		return {message: message};
	}
}

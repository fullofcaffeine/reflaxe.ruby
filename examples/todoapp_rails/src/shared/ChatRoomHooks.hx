package shared;

import shared.TodoHooks.DomId;
import shared.TodoHooks.Selector;

/** The stream and the selectors of the chat room, for the browser and the browser tests. **/
@:hotwireHooks
class ChatRoomHooks {
	static final stream:ChatRoomStream = "todoapp:chat";
	static final target:DomId = TodoHooks.chatListId;
	static final ready:Selector = ".chat-panel turbo-cable-stream-source[connected]";

	public static inline var panelId:DomId = TodoHooks.chatPanelId;
}

abstract ChatRoomStream(String) from String to String {}

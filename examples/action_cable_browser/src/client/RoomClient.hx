package client;

import channels.TypingChannel;
import channels.TypingChannel.TypingContract;
import js.Browser.document;
import rails.action_cable.Consumer;
import shared.RoomHooks;

/** The browser side of `TypingChannel`. Its params, its action data, and its payload have the types of the channel. **/
class RoomClient {
	static function main():Void {
		var button = document.getElementById(RoomHooks.BUTTON);
		var status = document.getElementById(RoomHooks.STATUS);
		if (button == null || status == null) {
			return;
		}
		var room = button.getAttribute("data-room");
		var subscription = TypingChannel.client.subscribe(Consumer.create(), {roomId: room}, {
			connected: () -> status.textContent = "connected",
			rejected: () -> status.textContent = "rejected",
			received: notice -> status.textContent = notice.userName + " is typing in " + notice.roomId
		});
		button.addEventListener("click", () -> subscription.perform(TypingContract.typing(), {userName: "Ada"}));
	}
}

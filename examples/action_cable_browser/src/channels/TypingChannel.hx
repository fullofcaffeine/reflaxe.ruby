package channels;

import rails.ActionCable;
import rails.action_cable.Action;
import rails.action_cable.Channel;
import rails.action_cable.Stream;
import rails.action_cable.SubscriptionParam;

typedef RoomParams = {
	var roomId:String;
}

typedef TypingData = {
	var userName:String;
}

typedef TypingNotice = {
	var roomId:String;
	var userName:String;
}

/** The names that both sides of the socket use. **/
class TypingContract {
	public static inline function roomId():SubscriptionParam<String> {
		return SubscriptionParam.named("roomId");
	}

	public static inline function stream(roomId:String):Stream<TypingNotice> {
		return Stream.named("typing:" + roomId);
	}

	public static inline function typing():Action<TypingData> {
		return Action.named("typing");
	}
}

/**
	Tells everybody in a room who is typing.

	With `user: data.userName` in place of `userName: data.userName`, Haxe stops at the
	broadcast. In plain Rails each browser shows "undefined is typing".
**/
@:railsChannel
class TypingChannel extends Channel<RoomParams, TypingNotice> {
	public function subscribed():Void {
		if (param(TypingContract.roomId()) == null) {
			reject();
			return;
		}
		streamFrom(TypingContract.stream(param(TypingContract.roomId())));
	}

	/** A public method is an action that the browser can `perform`. **/
	public function typing(data:TypingData):Void {
		var roomId = param(TypingContract.roomId());
		ActionCable.broadcast(TypingContract.stream(roomId), {roomId: roomId, userName: data.userName});
	}
}

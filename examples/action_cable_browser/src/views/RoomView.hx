package views;

import rails.action_view.HtmlNode;
import shared.RoomHooks;

@:railsTemplate("rooms/show")
class RoomView {
	public static function render(roomId:String):HtmlNode {
		return <main>
			<h1>Room ${roomId}</h1>
			<button id=${RoomHooks.BUTTON} type="button" data-room=${roomId}>I am typing</button>
			<p id=${RoomHooks.STATUS} role="status">connecting</p>
		</main>;
	}
}

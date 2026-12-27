package controllers;

import rails.macros.ControllerDsl.*;
import views.RoomView;

@:railsController
class RoomsController extends rails.action_controller.Base {
	public function show():Void {
		renderView(RoomView, {roomId: params().route("id")});
	}
}

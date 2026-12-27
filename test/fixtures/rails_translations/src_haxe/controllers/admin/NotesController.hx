package controllers.admin;

import i18n.Texts;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import views.admin.DeniedView;

/** The key names its whole path, so a namespace changes nothing. **/
@:railsController
class NotesController extends controllers.ApplicationController {
	public function index():Void {
		renderView(DeniedView, {message: Texts.admin.notes.denied({role: "Ada & Co"})}, {status: Status.forbidden});
	}
}

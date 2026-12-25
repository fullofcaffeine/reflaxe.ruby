package controllers;

import rails.I18n;
import rails.macros.ControllerDsl.*;

@:railsApplicationController
class ApplicationController extends rails.action_controller.Base {
	static final lifecycle = {
		beforeAction(chooseLocale);
	};

	// `/todos?locale=de` shows the headings of the board in German.
	function chooseLocale():Void {
		I18n.locale = I18n.availableLocale(params().get("locale")) ?? I18n.defaultLocale;
	}
}

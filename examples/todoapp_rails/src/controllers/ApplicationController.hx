package controllers;

import rails.I18n;
import rails.macros.ControllerDsl.*;

@:railsApplicationController
class ApplicationController extends rails.action_controller.Base {
	static final lifecycle = {
		aroundAction(useLocale);
	};

	// `/todos?locale=de` shows the headings of the board in German.

	@:rubyBlockArg
	function useLocale(action:() -> Void):Void {
		I18n.withLocale(I18n.availableLocale(params().get("locale")) ?? I18n.defaultLocale, action);
	}
}

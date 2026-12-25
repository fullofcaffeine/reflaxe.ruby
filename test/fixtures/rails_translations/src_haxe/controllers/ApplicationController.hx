package controllers;

import rails.I18n;
import rails.macros.ControllerDsl.*;

@:railsApplicationController
class ApplicationController extends rails.action_controller.Base {
	static final lifecycle = {
		beforeAction(chooseLocale);
	};

	/** A name from the request that is no locale of the app gives the default one. **/
	function chooseLocale():Void {
		I18n.locale = I18n.availableLocale(params().get("locale")) ?? I18n.defaultLocale;
	}
}

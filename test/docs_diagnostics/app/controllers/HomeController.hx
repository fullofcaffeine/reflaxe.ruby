package controllers;

import rails.action_view.Template;
import rails.macros.ControllerDsl.beforeAction;
import rails.macros.ViewMacro;
import services.PriceFormatter;
import views.CardView;

@:railsController
class HomeController extends rails.action_controller.Base {
	static final lifecycle = {
		beforeAction(loadPrice, {only: [index]});
	};

	var price:String;

	public function index():Void {
		ViewMacro.renderTemplate(this, Template.of(CardView), {eyebrow: "Price", title: price});
	}

	function loadPrice():Void {
		price = PriceFormatter.call(1299);
	}
}

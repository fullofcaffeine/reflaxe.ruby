package controllers;

import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.PageViews;

@:railsController
class PagesController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		ViewMacro.renderTemplate(this, Template.of(PageView), {name: "a", other: 1});
	}

	public function legacy():Void {
		ViewMacro.renderTemplate(this, (Template.existing("legacy/badge") : Template<{label:String}>), {label: "a"});
	}
}

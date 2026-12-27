package controllers;

import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.PageViews;

@:railsController
class PagesController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function exact():Void {
		ViewMacro.renderTemplate(this, Template.of(PageView), {name: "a", note: "b"});
	}

	public function extra():Void {
		ViewMacro.renderTemplate(this, Template.of(PageView), {name: "a", other: 1}); // warning: other
	}

	/** Rails gives the locals to the layout too, and this layout declares `title`. **/
	public function withLayout():Void {
		ViewMacro.renderTemplateWithLayout(this, Template.of(PageView), {name: "a", title: "t"}, Template.layout(PageLayout));
	}

	public function layoutExtra():Void {
		ViewMacro.renderTemplateWithLayout(this, Template.of(PageView), {name: "a", title: "t", other: 1}, Template.layout(PageLayout)); // warning: other
	}

	public function withStatus():Void {
		ViewMacro.renderTemplateWithLayoutStatus(this, Template.of(PageView), {name: "a", title: "t", other: 1}, Template.layout(PageLayout), // warning: other
			Status.ok);
	}

	public function empty():Void {
		ViewMacro.renderTemplate(this, Template.of(EmptyView), {});
	}

	public function emptyExtra():Void {
		ViewMacro.renderTemplate(this, Template.of(EmptyView), {one: 1, two: 2}); // warning: one, two
	}

	/** The path alone declares no locals. **/
	public function named():Void {
		ViewMacro.renderTemplate(this, Template.named("pages/show"), {name: "a", other: 1});
	}

	#if missing_local
	public function missing():Void {
		ViewMacro.renderTemplate(this, Template.of(PageView), {});
	}
	#end
}

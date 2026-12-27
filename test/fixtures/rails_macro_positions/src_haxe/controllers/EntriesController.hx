package controllers;

import models.Entry;
import models.Other;
import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ParamsMacro;
import rails.macros.ViewMacro;
import views.EntryView;

@:railsController
class EntriesController extends rails.action_controller.Base {
	static final TITLE = "Entries";
	static final lifecycle = [];

	public function show():Void {
		ViewMacro.renderTemplate(this, Template.of(EntryView), {name: TITLE});
	}

	public function create():Void {
		var attrs = ParamsMacro.requirePermit(params(), Entry.railsParamKey, [Entry.f.title]);
		attrs = ParamsMacro.mergeField(attrs, Entry.f.title, "x");
		Entry.create(attrs);
		head(Status.created);
	}
}

package controllers;

import helpers.Failure;
import models.Note;
import rails.action_view.Template;
import rails.macros.ControllerDsl.*;
import rails.macros.ViewMacro;
import views.NotesView;

@:railsController
class NotesController extends ApplicationController {
	public function action():Void {
		var reason = "action";
		throw reason; // raise:action
	}

	public function model():Void {
		Note.build({title: "kite"}).check(); // at:model
	}

	// Ruby gets one line for all of this, so it has the first Haxe line.
	public function helper():Void {
		respondTo(format -> { // at:helper
			format.html(() -> {
				Failure.stop("helper");
			});
		});
	}

	public function view():Void {
		ViewMacro.renderTemplate(this, Template.of(NotesView), {notes: [Note.build({title: "kite"})]}); // at:view
	}
}

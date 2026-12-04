import controllers.OwnedNotesController;
import models.OwnedNote;
import views.OwnedNoteView;

// Fixture for the RailsHx output ownership boundary.
//
// It emits one artifact of each kind that a Rails developer may also write by
// hand at the same path: a controller (`app/controllers/owned_notes_controller.rb`),
// a model (`app/models/owned_note.rb`) and an ERB view
// (`app/views/owned_notes/_note.html.erb`). `npm run test:rails-output-ownership`
// compiles it over prepared output trees and checks that a Rails-owned file at
// one of those paths stops the compile, and that RailsHx-owned files are
// rewritten.
class Main {
	static function main():Void {
		var controller:Class<OwnedNotesController> = OwnedNotesController;
		var model:Class<OwnedNote> = OwnedNote;
		// The OwnedNoteView import compiles the view into ERB; it has no Ruby constant.
		Sys.println(controller != null && model != null);
	}
}

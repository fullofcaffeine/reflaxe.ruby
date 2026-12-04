import controllers.NotesController;
import models.Note;
import views.NoteView;

// Rails fixture for the warm compile-server parity gate
// (`npm run test:warm-server-parity`).
//
// It emits one controller, one model and one ERB view. The gate adds and
// deletes one more of each between compiles through `haxe --wait` and checks
// the output tree, including `.railshx/manifest.json`, against a fresh compile.
class Main {
	static function main():Void {
		var controller:Class<NotesController> = NotesController;
		var model:Class<Note> = Note;
		// The NoteView import compiles the view into ERB; it has no Ruby constant.
		Sys.println(controller != null && model != null);
	}
}

import controllers.ApplicationController;
import controllers.NotesController;
import jobs.CountNotesJob;
import mailers.NoteMailer;
import models.Note;
import routes.AppRoutes;
import test_haxe.NoteHaxeTest;
import views.NoteTextView;

// Rails code that raises. `raise:NAME` marks the Haxe line that Rails must show.
// scripts/ci/source-map.js runs it.
@:rubyNoEmit
class Main {
	static function main() {
		var kept:Array<Class<Any>> = [
			ApplicationController,
			NotesController,
			CountNotesJob,
			NoteMailer,
			Note,
			NoteHaxeTest,
			NoteTextView
		];
		Sys.println(kept.length);
		var routes:Class<AppRoutes> = null;
		Sys.println(routes == null);
	}
}

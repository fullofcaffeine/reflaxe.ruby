import controllers.ApplicationController;
import controllers.NotesController;
import controllers.admin.NotesController as AdminNotesController;
import mailers.NoteMailer;
import reports.NoteReport;
import routes.AppRoutes;
import views.admin.DeniedView;
import views.note_mailer.CreatedHtmlView;
import views.note_mailer.CreatedTextView;
import views.notes.IndexView;

// An app with texts in two languages. `i18n/Texts.hx` is generated from
// `../config/locales`; `scripts/ci/rails-translations.js` proves that it is
// current, runs this app in Rails, and changes the locale files.
@:rubyNoEmit
class Main {
	static function main() {
		var kept:Array<Class<Any>> = [
			ApplicationController,
			NotesController,
			AdminNotesController,
			NoteMailer,
			NoteReport,
			DeniedView,
			CreatedHtmlView,
			CreatedTextView,
			IndexView
		];
		Sys.println(kept.length);
		var routes:Class<AppRoutes> = null;
		Sys.println(routes == null);
	}
}

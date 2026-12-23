import channels.TodosChannel;
import controllers.HomeController;
import controllers.SnippetController;
import jobs.ReminderJob;
import mailers.UserMailer;
import migrations.CreateTags;
import migrations.CreateTodos;
import migrations.UpdateTags;
import migrations.UpdateUsers;
import models.Todo;
import models.User;
import routes.AppRoutes;
import test_haxe.TodoHaxeTest;
import views.BadgeView;
import views.CardView;
import views.SnippetView;
import views.TodoFormView;
import views.TodoListView;
import views.WelcomeView;

// The correct RailsHx app behind the error messages that the docs quote.
//
// `test/docs_diagnostics/cases.json` makes one mistake at a time in a copy of
// this app, or of an example, and `npm run test:docs-diagnostics` compares the
// compiler output with the quoted text. Each file holds only what a case needs.
// The snippets of the docs compile in `SnippetView`, `SnippetController` and
// `Todo`.
class Main {
	static function main():Void {
		ReminderJob.performLater(42);
	}
}

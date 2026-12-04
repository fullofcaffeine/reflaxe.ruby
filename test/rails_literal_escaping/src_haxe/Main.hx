import migrations.CreateHostileNotes;
import models.HostileAccount;
import routes.HostileRoutes;
import test_haxe.models.HostileLiteralHaxeTest;
import views.AllowedSinkView;
import views.HandBuiltMarkupView;
import views.HostileLiteralView;
import views.TemplateExpressionView;

// Regression fixture for the RailsHx literal-escaping contract.
//
// A Haxe string literal is inert text. This fixture puts text that Ruby, ERB
// and HTML would each treat as live syntax into every RailsHx artifact kind
// (ERB text, HTML attributes, hand-built markup nodes, migrations, routes,
// route and model regex literals, generated tests). The snapshots show the
// escaped output, and `npm run test:rails-literal-escaping` renders and loads
// the output with Ruby to prove that the text survives unchanged and that
// nothing executes.
//
// The imports compile every artifact. Views, migrations, routes and tests
// become ERB or Rails-loaded files without a Ruby constant, so `main` names
// only the model, which is the one class here that Ruby can load by name.
class Main {
	static function main():Void {
		var model:Class<HostileAccount> = HostileAccount;
		Sys.println(model != null);
	}
}

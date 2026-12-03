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
class Main {
	static function main():Void {
		var view:Class<HostileLiteralView> = HostileLiteralView;
		var migration:Class<CreateHostileNotes> = CreateHostileNotes;
		var routes:Class<HostileRoutes> = HostileRoutes;
		var test:Class<HostileLiteralHaxeTest> = HostileLiteralHaxeTest;
		var handBuilt:Class<HandBuiltMarkupView> = HandBuiltMarkupView;
		var model:Class<HostileAccount> = HostileAccount;
		var sinks:Class<AllowedSinkView> = AllowedSinkView;
		var expressions:Class<TemplateExpressionView> = TemplateExpressionView;
		Sys.println(view != null && migration != null && routes != null && test != null && handBuilt != null && model != null && sinks != null
			&& expressions != null);
	}
}

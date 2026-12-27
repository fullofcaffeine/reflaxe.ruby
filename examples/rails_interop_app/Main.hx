import controllers.MixedController;
import controllers.ProductsController;
import services.TypedStats;
import views.ApplicationLayoutView;
import views.HaxeShellView;
import views.TypedWidgetView;

// Rails example: Haxe added to an existing Rails app.
//
// Demonstrates: one app combining existing Ruby/ERB, typed Haxe services, HHX
// views, and RailsHx controllers, one of them over a hand-written Ruby model.
// Mistake prevented: a wrong local passed to an existing ERB partial, a render
// of an ERB file that does not exist, a misspelled badge tone, and a wrong
// argument to an existing Ruby service.
// In plain Rails (general knowledge): a wrong local or a missing file fails
// when the page renders. A misspelled tone renders an unstyled badge, and
// `LegacyPriceFormatter.call("12.99")` shows "$0.13"; neither raises.
// Try it: the README section "What The Compiler Catches" lists one-line edits
// and the compile error for each.
// Negative fixtures: each file in `negative/` makes one of these mistakes and
// must fail to compile with the error it names; `npm run test:rails-interop`
// checks them (README section "Negative Fixtures").
// Type safety: imports resolve each generated Haxe/RailsHx surface before the
// Rails app is materialized; `TypedStats.summary` is checked as a typed service.
// IntelliSense: editors should complete controller/view/service classes and
// service method signatures.
// Ruby output: `app/controllers/mixed_controller.rb` and
// `app/controllers/products_controller.rb`, ERB under `app/views`,
// and `app/lib/railshx/generated/services/typed_stats.rb`. Existing Ruby calls
// and renders them like other Rails code.
class Main {
	static function main() {
		var controller:MixedController = null;
		var products:ProductsController = null;
		// The view imports compile the HHX classes into ERB. A template
		// class has no Ruby constant, so runtime code does not name it.
		Sys.println(controller == null && products == null);
		Sys.println(TypedStats.summary(["legacy Ruby", "typed Haxe"]));
	}
}

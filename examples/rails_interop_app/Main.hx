import controllers.MixedController;
import services.TypedStats;
import views.ApplicationLayoutView;
import views.HaxeShellView;
import views.TypedWidgetView;

// Rails example: Haxe added to an existing Rails app.
//
// Demonstrates: one app combining existing Ruby/ERB, typed Haxe services, HHX
// views, and RailsHx controllers.
// Mistake prevented: a wrong local passed to an existing ERB partial, a render
// of an ERB file that does not exist, and a wrong argument to an existing Ruby
// service.
// In plain Rails (general knowledge): each of these fails when the page
// renders.
// Try it: the README section "What The Compiler Catches" lists five one-line
// edits and the compile error for each.
// Type safety: imports resolve each generated Haxe/RailsHx surface before the
// Rails app is materialized; `TypedStats.summary` is checked as a typed service.
// IntelliSense: editors should complete controller/view/service classes and
// service method signatures.
// Ruby output: `app/controllers/mixed_controller.rb`, ERB under `app/views`,
// and `app/lib/railshx/generated/services/typed_stats.rb`. Existing Ruby calls
// and renders them like other Rails code.
class Main {
	static function main() {
		var controller:MixedController = null;
		var layoutView:Class<ApplicationLayoutView> = ApplicationLayoutView;
		var shellView:Class<HaxeShellView> = HaxeShellView;
		var widgetView:Class<TypedWidgetView> = TypedWidgetView;
		Sys.println(controller == null);
		Sys.println(layoutView != null);
		Sys.println(shellView != null);
		Sys.println(widgetView != null);
		Sys.println(TypedStats.summary(["legacy Ruby", "typed Haxe"]));
	}
}

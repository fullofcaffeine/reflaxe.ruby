import catalog.Item;
import controllers.PagesController;
import models.AuditLog;
import routes.AppRoutes;
import views.PageViews;

// Fixture for the warm compile-server parity gate: every kind of warning that
// is printed while Haxe types a module. Haxe does not type an unchanged module
// again, so each of them disappeared from a rebuild after an edit in `Quiet`.
//
// One warning of each site: RHX2009 for a component and for a render
// (`rails.macros.ViewLocals`), RHX2015 (`RailsViewRoots`, for the ERB file that
// the gate writes above the project), RHX2016 for a source column and for an
// untyped column, and RHX2017 (`ModelMacro`), and the controller that Rails
// cannot dispatch to (`RoutesDsl`). `HaxeWarnings` holds those of Haxe itself.
class Main {
	static function main():Void {
		var controller:Class<PagesController> = PagesController;
		var log:Class<AuditLog> = AuditLog;
		var item:Class<Item> = Item;
		Sys.println(controller != null && log != null && item != null);
		Sys.println(Quiet.label() + HaxeWarnings.describe(1));
	}
}

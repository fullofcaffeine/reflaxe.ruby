package routes;

import controllers.NotesController;
import rails.macros.RoutesDsl.*;

// Hostile literals in Haxe-owned routes.
//
// Route option values such as `defaults` are plain strings, and `rx(...)`
// constraints are Ruby `/.../` regex literals. `config/routes.rb` is Ruby that
// Rails evaluates at boot, and both literal kinds interpolate, so an unescaped
// `#{...}` here would run at application start. The smoke test evaluates the
// generated file against a recording stub and compares the recorded default
// and constraint with the text below.
@:railsRoutes
class HostileRoutes {
	static final routes = {
		defaults({note: "boot #{6 * 7} #{`echo PWNED`} #@secret #$0"}, {
			get("notes", to(NotesController, index), {asName: routeName("notes")});
		});
		constraints({id: rx("[0-9]+#{`echo PWNED_ROUTE`}#@secret")}, {
			get("notes/:id", to(NotesController, index), {asName: routeName("note")});
		});
	};
}

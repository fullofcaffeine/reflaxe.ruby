package controllers;

import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.TripPageView;

@:railsController
class TripsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function show():Void {
		ViewMacro.renderTemplate(this, Template.of(TripPageView), {trip: {routeCity: "Lima", routeStops: [], routeEnd: {stopStreet: "Last"}}});
	}
}

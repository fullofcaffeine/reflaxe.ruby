package views;

import rails.action_view.HtmlNode;
import views.TripView.Trip;

// Only its view-local helper reads the field of the local.
@:railsTemplate("trips/page")
@:railsTemplateAst("render")
class TripPageView {
	public static function render(locals:{trip:Trip}):HtmlNode {
		return <h1>${heading(locals.trip)}</h1>;
	}

	static function heading(trip:Trip):String {
		return "Trip to " + trip.routeCity;
	}
}

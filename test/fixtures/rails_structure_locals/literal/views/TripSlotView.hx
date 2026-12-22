package views;

import rails.action_view.HtmlNode;
import rails.action_view.Slot;
import views.TripView.Trip;

@:railsTemplate("trips/_trip_slot")
@:railsTemplateAst("render")
class TripSlotView {
	public static function render(locals:{trip:Trip, body:Slot}):HtmlNode {
		return <p>${locals.trip.routeCity}: ${locals.body}</p>;
	}
}

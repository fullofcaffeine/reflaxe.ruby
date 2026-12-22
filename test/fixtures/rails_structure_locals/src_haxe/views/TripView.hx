package views;

import rails.action_view.HtmlNode;

typedef Stop = {
	var stopStreet:String;
}

/** No class of the program has these fields. **/
typedef Trip = {
	var routeCity:String;
	var routeStops:Array<Stop>;
	var routeEnd:Stop;
}

typedef TripLocals = {
	var trip:Trip;
}

// Each place where a template reads a field of a structure: text, a nested
// field, an attribute, a condition, a helper tag, a loop item, and a
// view-local helper. By default each read is a Rails method call.

@:railsTemplate("trips/_trip")
@:railsTemplateAst("render")
class TripView {
	public static function render(locals:TripLocals):HtmlNode {
		return <section title=${locals.trip.routeCity}>
			<h2>${locals.trip.routeCity}</h2>
			<p>${locals.trip.routeEnd.stopStreet}</p>
			<if ${locals.trip.routeCity == "Lima"}><b>${label(locals.trip)}</b></if>
			<i><truncate text=${locals.trip.routeCity} length={10} /></i>
			<for ${stop in locals.trip.routeStops}><li>${stop.stopStreet}</li></for>
		</section>;
	}

	static function label(trip:Trip):String {
		return "City: " + trip.routeCity;
	}
}

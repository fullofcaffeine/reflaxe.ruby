package views;

import rails.action_view.Component as RailsComponent;
import rails.action_view.HtmlNode;
import rails.action_view.Slot;
import rails.action_view.Template;

typedef TripStop = {
	var city:String;
	var nights:Int;
}

typedef TripLocals = {
	var title:String;
	var stops:Array<TripStop>;
	var open:Bool;
}

// The markup has one expression of each kind that an editor must answer in.
// The accents and the emoji make a byte offset, a character offset and a
// UTF-16 offset different for everything after them.

@:railsTemplate("trips/show")
@:railsTemplateAst("render")
class TripView {
	public static function render(locals:TripLocals):HtmlNode {
		return <section id=${TripText.STOPS_ID} class="trip" title=${locals.title}>
			<h1>Réservé 🚆 ${locals.title}: ${ locals.stops.length } stops</h1>
			<p>${locals.title.toUpperCase()} ${TripText.anchor(locals.title, 2)}</p>
			<if ${locals.open}>
				<b ${TripText.LIST_HOOK}>open</b> <i ${TripText.STATE_HOOK}=${locals.title}>${locals.stops.length}</i>
			<else>
				<b>closed</b> <i>${locals.title.length}</i>
			</if>
			<for ${stop in locals.stops}>
				<li data-nights=${stop.nights}>${stop.city}</li>
			</for>
			<p>${locals.open ? "open" : locals.stops.length > 3 ? "long" : locals.title}</p>
			<p>${locals.stops.map(item -> item.city).join(", ")}</p>
			<link_to url=${TripText.STOPS_ID} class=${locals.title}>${locals.title} (${locals.stops.length})</link_to>
			<partial template=${Template.of(CityView)} locals=${{city: locals.title}} /> <partial template=${CityView} locals=${{city: "Porto"}} />
			<component component=${RailsComponent.of(StopView, "body")} locals=${{city: locals.title, body: Slot.content()}}>${locals.title}</component>
		</section>;
	}

	/** Code without markup in the same file: the control of the editor checks. **/
	static function summary(locals:TripLocals):String {
		final heading = locals.title;
		return TripText.anchor(heading, locals.stops.length);
	}
}

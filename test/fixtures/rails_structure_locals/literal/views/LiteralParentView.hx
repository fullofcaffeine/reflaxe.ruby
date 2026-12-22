package views;

import rails.action_view.Component as RailsComponent;
import rails.action_view.HtmlNode;
import rails.action_view.Slot;
import rails.action_view.Template;

@:railsTemplate("trips/_literal_parent")
@:railsTemplateAst("render")
class LiteralParentView {
	public static function render():HtmlNode {
		return <div>
			<partial template=${Template.of(TripView)} locals=${{trip: {routeCity: "Lima", routeStops: [{stopStreet: "Main"}], routeEnd: {stopStreet: "Last"}}}} />
			<component component=${RailsComponent.of(TripSlotView, "body")} locals=${{trip: {routeCity: "Quito", routeStops: [], routeEnd: {stopStreet: "Last"}}, body: Slot.content()}}>open</component>
			<partial template=${Template.of(UncertainView)} locals=${{
				shown: false,
				branch: {routeCity: "Cusco", routeStops: [], routeEnd: {stopStreet: "Last"}},
				passed: {routeCity: "Cusco", routeStops: [], routeEnd: {stopStreet: "Last"}}
			}} />
		</div>;
	}
}

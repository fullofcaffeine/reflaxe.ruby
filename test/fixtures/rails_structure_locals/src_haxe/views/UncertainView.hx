package views;

import rails.action_view.HtmlNode;
import support.TripSources;
import views.TripView.Trip;

typedef UncertainLocals = {
	var shown:Bool;
	var branch:Trip;
	var passed:Trip;
}

// Reads that an object literal does not always break: a read in one branch,
// and a read by ordinary Haxe code, which finds the key of a Hash.

@:railsTemplate("trips/_uncertain")
@:railsTemplateAst("render")
class UncertainView {
	public static function render(locals:UncertainLocals):HtmlNode {
		return <p><if ${locals.shown}>${locals.branch.routeCity}</if>${TripSources.describe(locals.passed)}</p>;
	}
}

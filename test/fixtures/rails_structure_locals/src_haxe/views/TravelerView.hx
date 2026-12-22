package views;

import rails.action_view.HtmlNode;

typedef Person = {
	var fullName:String;
}

// Positional parameter. `support.Traveler` has the field, so the value can be
// an object and the read is a method call in both modes.

@:railsTemplate("trips/_traveler")
@:railsTemplateAst("render")
class TravelerView {
	public static function render(person:Person):HtmlNode {
		return <p>${person.fullName}</p>;
	}
}

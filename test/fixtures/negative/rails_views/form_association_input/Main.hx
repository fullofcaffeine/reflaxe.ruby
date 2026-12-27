import models.Trip;
import rails.action_view.HtmlNode;

// Only `<field_errors>` takes an association: an input needs a column.

@:railsTemplate("trips/bad_association_input")
class BadAssociationInputView {
	public static function render(trip:Trip):HtmlNode {
		return <form_with model=${trip} url="/trips"><number_field name=${Trip.a.city} /></form_with>;
	}
}

class Main {
	static function main() {}
}

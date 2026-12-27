import models.City;
import models.Trip;
import rails.action_view.HtmlNode;
import views.TripViews.TripInputsView;

// A partial by its view class has the locals of `render`.

@:railsTemplate("trips/bad_partial")
class BadPartialView {
	public static function render(city:City):HtmlNode {
		return <partial template=${TripInputsView} locals=${{trip: city}} />;
	}
}

class Main {
	static function main() {}
}

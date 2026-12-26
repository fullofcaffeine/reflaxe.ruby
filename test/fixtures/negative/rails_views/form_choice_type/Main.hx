import models.City;
import models.Pace;
import models.Rating;
import models.Trip;
import rails.action_view.HtmlNode;

@:railsTemplate("trips/bad_types")
class BadTypesView {
	public static function render(trip:Trip, cities:Array<City>, sizes:Array<{label:String, value:String}>):HtmlNode {
		return <form_with model=${trip} url="/trips">
			<select name=${Trip.f.cityId} options=${cities} value=${City.f.name} label=${City.f.name} />
			<select name=${Trip.f.cityId} options=${cities} value=${city -> city.name} label=${City.f.name} />
			<select name=${Trip.f.rating} options=${Pace} />
			<select name=${Trip.f.nights} options=${sizes} />
			<select name=${Trip.f.nights} options=${["one", "two"]} />
			<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${City.f.name} multiple />
			<collection_radio_buttons name=${Trip.f.pace} options=${Rating} />
			<collection_check_boxes name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${City.f.name} />
			<select name=${Trip.f.size} options=${[{label: "Two", value: 2}]} />
		</form_with>;
	}
}

class Main {
	static function main() {}
}

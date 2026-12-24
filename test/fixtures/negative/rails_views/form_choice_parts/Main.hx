import models.City;
import models.Pace;
import models.Region;
import models.Trip;
import rails.action_view.HtmlNode;

@:railsTemplate("trips/bad_parts")
class BadPartsView {
	public static function render(trip:Trip, cities:Array<City>, regions:Array<Region>, paces:Array<Pace>):HtmlNode {
		return <form_with model=${trip} url="/trips">
			<select name=${Trip.f.cityId} options=${cities} />
			<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} />
			<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${Region.f.name} />
			<select name=${Trip.f.pace} options=${paces} />
			<select name=${Trip.f.pace} options=${Pace} value=${pace -> pace} />
			<select name=${Trip.f.size} options=${trip} />
			<select name=${Trip.f.cityId} options=${regions} group=${Region.a.cities} value=${City.f.id} label=${City.f.name} />
			<collection_radio_buttons name=${Trip.f.cityId} options=${regions} group=${Region.a.cities} group_label=${Region.f.name} value=${City.f.id} label=${City.f.name} />
		</form_with>;
	}
}

class Main {
	static function main() {}
}

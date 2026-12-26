package views;

import models.City;
import models.Pace;
import models.Rating;
import models.Region;
import models.Trip;
import rails.action_view.H;
import rails.action_view.HtmlNode;

typedef SizeChoice = {
	var label:String;
	var value:String;
}

/** The common forms: rows by column refs, an enum, and a list of texts. **/
@:railsTemplate("trips/_form")
class TripFormView {
	public static function render(trip:Trip, cities:Array<City>, sizes:Array<String>):HtmlNode {
		return <form_with model=${trip} url="/trips" local>
			<select name=${Trip.f.cityId} options=${cities} value=${City.f.id} label=${City.f.name} prompt="Choose a city" class="wide" required />
			<select name=${Trip.f.returnCityId} options=${City.order(City.f.name.desc())} value=${City.f.id} label=${City.f.nickname} include_blank="No return" />
			<select name=${Trip.f.pace} options=${Pace} />
			<select name=${Trip.f.rating} options=${Rating} include_blank />
			<select name=${Trip.f.size} options=${sizes} />
			<select name=${Trip.f.nights} options=${[1, 2, 7]} />
			<submit>Save</submit>
		</form_with>;
	}
}

/** The same fields with functions of the row, groups, radio buttons, and a list that the controller makes. **/
@:railsTemplate("trips/_details")
class TripDetailsView {
	static function cityLabel(city:City):String {
		return city.name + " (" + city.nickname + ")";
	}

	public static function render(trip:Trip, regions:Array<Region>, cities:Array<City>, sizes:Array<SizeChoice>):HtmlNode {
		return <form_with model=${trip} url="/trips" local>
			<select name=${Trip.f.cityId} options=${regions} group=${Region.a.cities} group_label=${Region.f.name} value=${City.f.id} label=${City.f.name} />
			<collection_radio_buttons name=${Trip.f.returnCityId} options=${cities} value=${city -> city.id} label=${cityLabel} />
			<collection_radio_buttons name=${Trip.f.pace} options=${Pace} class="pace" />
			<select name=${Trip.f.rating} options=${Rating} selected=${5} label=${rating -> "Rating " + (rating == Rating.VeryGood ? "*****" : "*")} />
			<select name=${Trip.f.size} options=${sizes} data-role="size" />
			<submit>Save</submit>
		</form_with>;
	}
}

/** The inputs of the scaffold: one tag for each type of column, and the messages of a missing record. **/
@:railsTemplate("trips/_inputs")
class TripInputsView {
	public static function render(trip:Trip):HtmlNode {
		return <form_with model=${trip} url="/trips" local>
			<hidden_field name="source" value="web" id="trip-source" data-role="source" />
			${H.hiddenField("note", "plain")}
			<number_field name=${Trip.f.nights} min=${1} />
			<date_field name="starts_on" />
			<datetime_field name="leaves_at" />
			<time_field name="opens_at" class="short" />
			<field_errors name=${Trip.a.city} style="color: red" />
			<submit>Save</submit>
		</form_with>;
	}
}

/** A partial by its view class. The compiler checks the locals. **/
@:railsTemplate("trips/new")
class TripNewView {
	public static function render(trip:Trip):HtmlNode {
		return <partial template=${TripInputsView} locals=${{trip: trip}} />;
	}
}

/** Readers that are methods, structure rows, and choices of more than one value. **/
@:railsTemplate("regions/_form")
class RegionFormView {
	public static function render(region:Region, cities:Array<City>):HtmlNode {
		return <form_with model=${region} url="/regions" local>
			<collection_check_boxes name="cityIds" options=${cities} value=${City.f.id} label=${city -> city.fullName()} />
		</form_with>;
	}
}

@:railsTemplate("regions/_list")
class RegionListView {
	public static function render(region:Region, regions:Array<Region>, cities:Array<City>):HtmlNode {
		return <form_with model=${region} url="/regions" local>
			<select name="cityIds" options=${cities} value=${City.f.id} label=${city -> city.name.toUpperCase()} multiple size=${4} />
			<select name="note" options=${regions} group=${region -> region.cities} group_label=${region -> region.name} value=${city -> city.id} label=${city -> city.name} />
			<select name="pace" options=${[Pace.Slow, Pace.Fast]} label=${pace -> pace.describe()} />
			<collection_radio_buttons name="size" options=${[{label: "Small", value: "S"}, {label: "Large <L>", value: "L"}]} checked="L" />
			<select name="nights" options=${[{label: "Weekend", value: 2}, {label: "Week", value: 7}]} />
			<select name="open" options=${[{label: "Yes", value: true}, {label: "No", value: false}]} />
		</form_with>;
	}
}

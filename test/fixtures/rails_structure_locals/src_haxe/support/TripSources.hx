package support;

import views.TripView.Trip;
import views.TravelerView.Person;

/** Its field gives a structure `{fullName:String}` a class that can be the value. **/
class Traveler {
	public var fullName:String;

	public function new(fullName:String) {
		this.fullName = fullName;
	}
}

class TripSources {
	/** The render calls that pass this value do not show that it is an object literal. **/
	public static function trip():Trip {
		return {routeCity: "Lima", routeStops: [{stopStreet: "Main"}], routeEnd: {stopStreet: "Last"}};
	}

	public static function traveler():Person {
		return new Traveler("Ada");
	}

	public static function describe(trip:Trip):String {
		return "to " + trip.routeCity;
	}
}

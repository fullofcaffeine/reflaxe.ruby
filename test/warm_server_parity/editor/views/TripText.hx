package views;

/** Values and helpers that `TripView` uses in its markup. **/
class TripText {
	public static inline var STOPS_ID = "trip-stops";
	public static inline final LIST_HOOK = "data-trip-list";
	public static inline final STATE_HOOK = "data-trip-state";

	public static inline function anchor(name:String, level:Int):String {
		return name.toUpperCase();
	}
}

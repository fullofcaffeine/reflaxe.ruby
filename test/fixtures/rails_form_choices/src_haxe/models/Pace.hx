package models;

enum abstract Pace(String) {
	var Slow = "slow";
	var InBetween = "in_between";
	var Fast = "fast";

	public function describe():String {
		return switch (abstract) {
			case Slow: "Take your time";
			case InBetween: "A bit of both";
			case Fast: "Hurry";
		}
	}
}

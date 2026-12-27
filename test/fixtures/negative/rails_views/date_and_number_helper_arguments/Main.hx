import rails.action_view.H;

/** Each statement gives one date or number helper an argument of the wrong type. **/
class Main {
	static function main() {
		H.timeAgoInWords(3600, true);
		H.distanceOfTimeInWords(Date.now(), 3600, true);
		H.timeTag("now", "Right now", []);
		H.numberToPhone(5551234, true, "-", null, 1);
		H.numberToHumanSize("large", 2);
		H.numberWithPrecision("large", 2, false, null, null, null);
		H.numberWithDelimiter("large", null, null);
	}
}

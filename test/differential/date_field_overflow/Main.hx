// A Date field outside its range moves the next field: day 32 of January is the
// first of February. Ruby's Time.local raises for most of these.
class Main {
	static function check(name:String, value:Void->Dynamic) {
		var text = try Std.string(value()) catch (e:Dynamic) "error";
		Sys.println(name + ": " + text);
	}

	static function main() {
		check("day 32", () -> new Date(2024, 0, 32, 1, 2, 3));
		check("day 0", () -> new Date(2024, 0, 0, 1, 2, 3));
		check("day -5", () -> new Date(2024, 0, -5, 1, 2, 3));
		check("30 February", () -> new Date(2024, 1, 30, 0, 0, 0));
		check("31 February", () -> new Date(2023, 1, 31, 0, 0, 0));
		check("month 12", () -> new Date(2024, 12, 1, 0, 0, 0));
		check("month -1", () -> new Date(2024, -1, 1, 0, 0, 0));
		check("month 25, day 31", () -> new Date(2024, 25, 31, 0, 0, 0));
		check("month -13", () -> new Date(2024, -13, 31, 0, 0, 0));
		check("hour 24", () -> new Date(2024, 0, 1, 24, 0, 0));
		check("hour 25", () -> new Date(2024, 0, 1, 25, 0, 0));
		check("hour -1", () -> new Date(2024, 0, 1, -1, 0, 0));
		check("hour 100", () -> new Date(2024, 0, 1, 100, 0, 0));
		check("minute 60", () -> new Date(2024, 0, 1, 0, 60, 0));
		check("minute -1", () -> new Date(2024, 0, 1, 0, -1, 0));
		check("second 60", () -> new Date(2024, 0, 1, 0, 0, 60));
		check("second -1", () -> new Date(2024, 0, 1, 0, 0, -1));
		check("second 100000", () -> new Date(2024, 0, 1, 0, 0, 100000));
		check("all fields", () -> new Date(2024, 14, 45, 30, 70, 80));
		check("text 31 February", () -> Date.fromString("2024-02-31"));
		check("text with time", () -> Date.fromString("2024-02-31 10:00:00"));
		check("text month 13", () -> Date.fromString("2024-13-01"));
		check("text day 32", () -> Date.fromString("2024-01-32"));
		check("text hour 25", () -> Date.fromString("2024-01-01 25:00:00"));
		check("text time only", () -> Date.fromString("25:00:00").getTime());
		check("before 1970", () -> new Date(1969, 11, 31, 0, 0, 0));
		check("weekday", () -> new Date(2024, 0, 32, 1, 2, 3).getDay());
		check("delta", () -> DateTools.delta(new Date(2024, 0, 31, 0, 0, 0), DateTools.days(1)));
		check("month days", () -> DateTools.getMonthDays(new Date(2024, 13, 1, 0, 0, 0)));
		check("format", () -> DateTools.format(new Date(2024, 0, 32, 1, 2, 3), "%Y-%m-%d %H:%M:%S %e %D %T"));
	}
}

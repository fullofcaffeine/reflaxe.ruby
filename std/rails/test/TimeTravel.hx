package rails.test;

import rails.active_support.Duration;
import rails.active_support.TimeWithZone;

/**
	Changes the time of a test: Rails' `ActiveSupport::Testing::TimeHelpers`.

	`Date.now()`, `RailsTime.current()` and the timestamps of a record use the
	changed time. Rails gives the real time back after each test. With a `body`,
	only the code in it has the changed time, and `travelTo`, `travel` and
	`freezeTime` cannot start again inside that body: Rails raises.

	A time is a Rails or a Ruby time, or a Ruby date (its first second in the zone
	of the app). Rails removes the fraction of the second. The compiler lowers the
	calls, in Minitest and in RSpec.
**/
extern class TimeTravel {
	/** `travel_to(time)`. **/
	@:railsTestInclude("ActiveSupport::Testing::TimeHelpers", "rails.rspec")
	overload public static function travelTo(time:TimeWithZone, ?body:Void->Void):Void;

	@:railsTestInclude("ActiveSupport::Testing::TimeHelpers", "rails.rspec")
	overload public static function travelTo(time:ruby.Time, ?body:Void->Void):Void;

	@:railsTestInclude("ActiveSupport::Testing::TimeHelpers", "rails.rspec")
	overload public static function travelTo(date:ruby.Date, ?body:Void->Void):Void;

	/** `travel(duration)`: moves the time, for example by `2.days()` or `(-1).hours()`. **/
	@:railsTestInclude("ActiveSupport::Testing::TimeHelpers", "rails.rspec")
	public static function travel(duration:Duration, ?body:Void->Void):Void;

	/** `travel_back`: gives the real time back. With a `body`, only the code in it has the real time. **/
	@:railsTestInclude("ActiveSupport::Testing::TimeHelpers", "rails.rspec")
	public static function travelBack(?body:Void->Void):Void;

	/** `freeze_time`: the time stops now. **/
	@:railsTestInclude("ActiveSupport::Testing::TimeHelpers", "rails.rspec")
	public static function freezeTime(?body:Void->Void):Void;
}

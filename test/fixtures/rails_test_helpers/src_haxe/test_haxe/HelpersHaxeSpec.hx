package test_haxe;

import rails.test.Dsl.*;
import test_haxe.HelpersHaxeTest.MinitestFailure;

@:native("RSpec::Expectations::ExpectationNotMetError")
extern class RspecFailure {}

@:railsTestAdapter("rails.rspec")
@:railsTest("helpers_haxe_spec")
class HelpersHaxeSpec extends HelperChecks {
	@:railsTests
	static function define():Void {
		setup(() -> HelperChecks.realTime());
		test("typed factories use the Ruby definitions", () -> HelperChecks.factories());
		test("includes and notIncludes compare values", () -> HelperChecks.membership(RspecFailure));
		test("a request test reads the flash, the session and the cookies", () -> HelperChecks.flashSessionAndCookies(RspecFailure));
		test("params sends nested attributes", () -> HelperChecks.nestedAttributes(RspecFailure));
		test("create and update take nested attributes", () -> HelperChecks.nestedWrites(RspecFailure));
		test("nested attributes have nested attributes", () -> HelperChecks.deeperWrites(RspecFailure));
		test("Rails refuses more nested records than the limit", () -> HelperChecks.nestedLimit(RspecFailure));
		test("a form has the inputs of nested attributes", () -> HelperChecks.nestedForm(RspecFailure, MinitestFailure));
		test("a test counts and runs jobs", () -> HelperChecks.jobs(RspecFailure));
		test("a test counts mails", () -> HelperChecks.mails(RspecFailure, MinitestFailure));
		test("the time changes until the end of the test", () -> HelperChecks.travelsAndStays(RspecFailure));
		test("the time changes in a block", () -> HelperChecks.travelsInABlock(RspecFailure));
	}
}

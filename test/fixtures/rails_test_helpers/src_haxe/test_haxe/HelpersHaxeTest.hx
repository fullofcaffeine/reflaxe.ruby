package test_haxe;

import rails.test.Dsl.*;

@:native("Minitest::Assertion")
extern class MinitestFailure {}

@:railsTest("helpers_haxe_test")
class HelpersHaxeTest extends HelperChecks {
	@:railsTests
	static function define():Void {
		setup(() -> HelperChecks.realTime());
		test("typed factories use the Ruby definitions", () -> HelperChecks.factories());
		test("includes and notIncludes compare values", () -> HelperChecks.membership(MinitestFailure));
		test("a request test reads the flash, the session and the cookies", () -> HelperChecks.flashSessionAndCookies(MinitestFailure));
		test("params sends nested attributes", () -> HelperChecks.nestedAttributes(MinitestFailure));
		test("create and update take nested attributes", () -> HelperChecks.nestedWrites(MinitestFailure));
		test("nested attributes have nested attributes", () -> HelperChecks.deeperWrites(MinitestFailure));
		test("Rails refuses more nested records than the limit", () -> HelperChecks.nestedLimit(MinitestFailure));
		test("a form has the inputs of nested attributes", () -> HelperChecks.nestedForm(MinitestFailure, MinitestFailure));
		test("a test counts and runs jobs", () -> HelperChecks.jobs(MinitestFailure));
		test("a test counts mails", () -> HelperChecks.mails(MinitestFailure, MinitestFailure));
		test("the time changes until the end of the test", () -> HelperChecks.travelsAndStays(MinitestFailure));
		test("the time changes in a block", () -> HelperChecks.travelsInABlock(MinitestFailure));
	}
}

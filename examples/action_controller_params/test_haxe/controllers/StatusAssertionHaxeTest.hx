package test_haxe.controllers;

import rails.action_controller.Status;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

// Haxe-authored Rails request test for runtime `Status` values in assertions.
//
// Demonstrates: `assertResponse` takes the same typed `Status` as `render`,
// `redirect_to` and `head`. A `Status` that is only known at runtime
// (`Status.named(name)`, or a `Status` parameter) is a String in Haxe.
// Type safety: `assertResponse("accepted")` does not compile; the argument
// must be a `Status`.
// Mistake prevented: `assert_response "accepted"` in Ruby. Rails accepts a
// Symbol or an Integer there, and raises
// `ArgumentError: Invalid response code: accepted` for a String.
// Rails output: `test/generated/controllers/status_assertion_haxe_test.rb`,
// where each runtime status reaches `assert_response` as `value.to_sym()`.
// The paths are plain strings because this example has Rails-owned routes
// with no generated route helpers; see `examples/todoapp_rails` for
// `Routes.*Path()`.
@:railsTest("controllers/status_assertion_haxe_test")
class StatusAssertionHaxeTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("assertResponse accepts a runtime named Status", () -> {
			var statusName = "accepted";
			get("/runtime-head-named-status");
			assertResponse(Status.named(statusName));
		});

		test("assertResponse accepts a Status passed through a parameter", () -> {
			function expectStatus(status:Status):Void {
				assertResponse(status);
			}
			get("/runtime-head-status");
			expectStatus(Status.noContent);
		});

		test("assertResponse accepts a literal named Status", () -> {
			get("/runtime");
			assertResponse(Status.named("ok"));
		});
	}
}

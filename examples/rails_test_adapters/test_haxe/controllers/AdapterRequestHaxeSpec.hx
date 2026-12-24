package test_haxe.controllers;

import rails.action_controller.Status;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;
import ruby.StandardError;

// Demonstrates RSpec request-spec lowering. Haxe authors keep typed request
// helper calls, and RailsHx emits ordinary RSpec request helper usage.
// The example has no routes: the RSpec app of `npm run test:scaffold-cli`
// gives "/" a page with the heading "ok" and redirects "/legacy" to "/".
@:railsTestAdapter("rails.rspec")
@:railsTest("controllers/adapter_request_haxe_spec")
class AdapterRequestHaxeSpec extends RequestTestCase {
	// `@home` in the spec. RSpec keeps the instance variables of `before` for the example.
	static var home:String;

	@:railsTests
	static function define():Void {
		setup(() -> {
			home = "/";
		});

		test("rspec adapter emits request expectations", () -> {
			get("/");
			assertResponse(Status.ok);
			includes(responseBody(), "ok");
		});

		test("rspec adapter emits redirect expectations", () -> {
			get("/legacy");
			assertRedirectedTo("/");
			followRedirect();
			assertSelect("h1", {text: "ok", count: 1});
			assertRaises(StandardError, () -> followRedirect());
		});

		test("rspec examples read the variables of setup", () -> {
			get(home, {params: {page: "2"}});
			assertSelect("h1");
		});
	}
}

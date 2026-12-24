package test_haxe;

import mailers.AlertMailer;
import rails.test.ActionMailerAssert.*;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

// `assertEnqueuedEmails` and `assertEmails` on the same `deliverLater` call.
// The first only puts the mail in the queue. The second also sends it. The
// events of the delivery callbacks show the difference, so each test fails if
// the compiler emits the other Rails helper.
@:railsTest("mailers/alert_mailer_haxe_test")
class AlertMailerHaxeTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		setup(() -> AlertMailer.events.resize(0));
		test("deliverLater puts the mail in the queue and does not send it", () -> {
			assertEnqueuedEmails(1, () -> AlertMailer.withParams({email: "ada@example.test", account: "ops"}).warn().deliverLater());
			equal(0, AlertMailer.events.length);
		});
		test("assertEmails sends the mail of deliverLater", () -> {
			assertEmails(1, () -> AlertMailer.withParams({email: "ada@example.test", account: "ops"}).warn().deliverLater());
			equal(["start", "end", "sent warn"], AlertMailer.events);
		});
	}
}

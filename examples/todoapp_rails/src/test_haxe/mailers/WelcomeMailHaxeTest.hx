package test_haxe.mailers;

import jobs.SendWelcomeEmailJob;
import rails.test.ActiveJobAssert.*;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.MailDeliveries;
import test_haxe.models.TodoappModelTest;

@:railsTest("mailers/welcome_mail_haxe_test")
class WelcomeMailHaxeTest extends TodoappModelTest {
	@:railsTests
	static function define():Void {
		test("only a stored new user enqueues the welcome job", () -> {
			assertEnqueuedJobs(1, SendWelcomeEmailJob, () -> {
				var user = TodoappModelTest.createUser("Mail Reader", "mail-once@example.test", Member);
				user.update({name: "Renamed Reader"});
				// The email is taken, so this user is not stored.
				TodoappModelTest.createUser("Second Reader", "mail-once@example.test", Member);
			});
		});

		test("the job delivers both parts of the welcome mail", () -> {
			assertDifference(() -> MailDeliveries.all().length, 1, () -> {
				performEnqueuedJobs(() -> {
					TodoappModelTest.createUser("Mail Reader", "mail-parts@example.test", Maintainer);
				});
			});

			var mail = MailDeliveries.all().pop();
			equal("Welcome to RailsHx Todo", mail.subject());
			equal(["mail-parts@example.test"], mail.to());
			equal(["railshx@example.test"], mail.from());
			includes(mail.htmlPart().body().decoded(), "<h1>Welcome, Mail Reader!</h1>");
			includes(mail.htmlPart().body().decoded(), "<strong>Maintainer</strong>");
			includes(mail.textPart().body().decoded(), "Welcome, Mail Reader!");
			includes(mail.textPart().body().decoded(), "Your role is Maintainer.");
		});

		test("the job is discarded when the user is gone", () -> {
			var user = TodoappModelTest.createUser("Mail Reader", "mail-gone@example.test", Member);
			user.destroy();

			assertNoDifference(() -> MailDeliveries.all().length, () -> {
				performEnqueuedJobs(() -> {
					SendWelcomeEmailJob.performLater(user);
				});
			});
		});
	}
}

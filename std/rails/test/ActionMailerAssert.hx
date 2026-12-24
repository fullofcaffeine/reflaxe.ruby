package rails.test;

/**
	Typed test helpers for Action Mailer.

	Using one of these helpers in an `@:railsTest` body asks the compiler to
	include Rails' own `ActionMailer::TestHelper` in the generated test. The
	compiler lowers the call to the block form of the Rails helper. An RSpec file
	has `expect { ... }.to have_enqueued_mail.once` for `assertEnqueuedEmails`, and
	the Rails helper for `assertEmails`, because `rspec-rails` has no matcher that
	also sends the mails of `deliverLater`.
**/
class ActionMailerAssert {
	/** `assert_emails(count) { ... }`: `body` sends exactly `count` mails, also through `deliverLater`. **/
	@:railsTestInclude("ActionMailer::TestHelper")
	public static function assertEmails(count:Int, body:Void->Void):Void {
		throw "rails.test.ActionMailerAssert.assertEmails must be lowered by reflaxe.ruby.";
	}

	/** `assert_enqueued_emails(count) { ... }`: `body` calls `deliverLater` exactly `count` times. The mails are not sent. **/
	@:railsTestInclude("ActionMailer::TestHelper")
	public static function assertEnqueuedEmails(count:Int, body:Void->Void):Void {
		throw "rails.test.ActionMailerAssert.assertEnqueuedEmails must be lowered by reflaxe.ruby.";
	}
}

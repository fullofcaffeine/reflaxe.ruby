package rails.test;

/**
	Typed Minitest helpers for Action Mailer.

	Using one of these helpers in an `@:railsTest` body asks the compiler to
	include Rails' own `ActionMailer::TestHelper` in the generated test. The
	compiler lowers the call to the block form of the Rails helper. RSpec is
	rejected until RailsHx has a verified contract for it.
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

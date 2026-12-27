package rails.test;

import rails.action_mailer.MailMessage;

/**
	The mails that the `:test` delivery method has collected.

	Rails clears the list before each request test, but not before a model test.
	A model test can count the change with `assertDifference`, and read the
	newest mail with `all().pop()`.
**/
@:native("ActionMailer::Base")
extern class MailDeliveries {
	/** `ActionMailer::Base.deliveries`, oldest first. **/
	@:native("deliveries")
	public static function all():Array<MailMessage>;
}

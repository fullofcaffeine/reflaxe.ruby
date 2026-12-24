package rails.action_mailer;

/**
	The typed header options of a mailer `defaults(...)` declaration.

	ActionMailer's class macro `default from: "...", reply_to: "..."` sets the
	headers that every message of the mailer starts with; a header that a
	`mail(...)` call passes wins. `rails.macros.MailerDsl.defaults` checks an
	object literal against this type and lowers each Haxe field to the Rails
	option of the same name in snake_case (`replyTo` becomes `reply_to`). A key
	that is not listed here is a compile error (RHX2032), so a misspelled header
	cannot become a custom mail header in silence.

	The values are written into the class body, which Ruby runs once when it
	loads the mailer. So a value is known at compile time: a `String` literal, an
	`Array<String>` literal, or a `static inline final` constant. For a value that
	changes per message, name a private method of the mailer that returns it.
	Rails calls the method when `mail(...)` does not pass the header.
**/
typedef MailDefaults = {
	@:optional var from:MailAddress;
	@:optional var replyTo:MailAddress;
	@:optional var to:MailAddress;
	@:optional var cc:MailAddress;
	@:optional var bcc:MailAddress;
	@:optional var subject:String;
	@:optional var returnPath:String;
	@:optional var charset:String;
	@:optional var contentType:String;
	@:optional var mimeVersion:String;
	@:optional var partsOrder:Array<String>;
}

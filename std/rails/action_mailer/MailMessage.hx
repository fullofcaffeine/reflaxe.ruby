package rails.action_mailer;

/**
	A built mail message, for code and tests that read it (`Mail::Message`).

	`MessageDelivery` extends this class, because Rails forwards every reader of
	`ActionMailer::MessageDelivery` to the message. The first read runs the mail
	action, so it also renders the templates: a missing template raises there.
	A mail that is only built, and not read, does not render anything.

	Each header reader answers `null` when the mail does not have that header.
	`htmlPart()` and `textPart()` answer `null` for a mail with one body; read
	that one with `body()`.
**/
@:native("Mail::Message")
extern class MailMessage {
	public function subject():Null<String>;

	/** The recipient addresses, always as a list. **/
	public function to():Null<Array<String>>;

	public function from():Null<Array<String>>;

	public function cc():Null<Array<String>>;

	public function bcc():Null<Array<String>>;

	@:native("reply_to")
	public function replyTo():Null<Array<String>>;

	@:native("multipart?")
	public function isMultipart():Bool;

	@:native("html_part")
	public function htmlPart():Null<MailMessage>;

	@:native("text_part")
	public function textPart():Null<MailMessage>;

	/** The body; `body().decoded()` is the text that the template rendered. **/
	public function body():MailBody;
}

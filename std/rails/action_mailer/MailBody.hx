package rails.action_mailer;

/** The body of a mail message or of one part of it (`Mail::Body`). **/
@:native("Mail::Body")
extern class MailBody {
	/** The text without its transfer encoding (base64 or quoted-printable). **/
	public function decoded():String;
}

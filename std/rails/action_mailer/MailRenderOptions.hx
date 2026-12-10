package rails.action_mailer;

/**
	Keyword options of a mailer `render(...)` call inside a `mail` format
	block.

	`locals` is a `MailRenderLocals`: `MailerMacro.mailHtml`, `mailText`, and
	`mailMultipart` pass locals that they checked against the
	`Template<TLocals>`; a hand-written object warns that nothing checks it.
**/
typedef MailRenderOptions = {
	var template:String;
	@:optional var locals:MailRenderLocals;
	@:optional var layout:MailLayout;
}

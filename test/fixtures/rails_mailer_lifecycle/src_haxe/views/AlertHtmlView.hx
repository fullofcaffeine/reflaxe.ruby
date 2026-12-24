package views;

import rails.action_view.HtmlNode;

typedef AlertLocals = {
	var account:String;
	var action:String;
}

@:railsTemplate("alert_mailer/warn")
@:railsTemplateAst("render")
class AlertHtmlView {
	public static function render(locals:AlertLocals):HtmlNode {
		return <p>${locals.account} ${locals.action}</p>;
	}
}

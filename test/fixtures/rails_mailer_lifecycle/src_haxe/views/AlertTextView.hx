package views;

import rails.action_view.HtmlNode;

@:railsTemplate("alert_mailer/warn.text.erb")
@:railsTemplateAst("render")
class AlertTextView {
	public static function render(account:String):HtmlNode {
		return <>Alert: ${account}</>;
	}
}

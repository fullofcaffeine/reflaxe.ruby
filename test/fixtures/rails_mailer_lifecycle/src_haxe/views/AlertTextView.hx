package views;

import rails.action_view.HtmlNode;

@:railsTemplate("alert_mailer/warn.text.erb")
@:railsTemplateAst("render")
class AlertTextView {
	// The formatter does not know a markup fragment.
	// @formatter:off
	public static function render(account:String):HtmlNode {
		return <>Alert: ${account}</>;
	}
	// @formatter:on
}

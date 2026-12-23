package views;

import rails.action_view.HtmlNode;

@:railsTemplate("user_mailer/welcome")
@:railsTemplateAst("render")
class WelcomeView {
	public static function render():HtmlNode {
		return <p>Welcome</p>;
	}
}

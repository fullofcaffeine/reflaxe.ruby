package views;

import rails.action_view.HtmlNode;

@:railsTemplate("user_mailer/welcome")
class WelcomeEmailHtmlView {
	public static function render(name:String, roleLabel:String):HtmlNode {
		return <section>
			<h1>Welcome, ${name}!</h1>
			<p>Your RailsHx Todo account is ready. Your role is <strong>${roleLabel}</strong>.</p>
		</section>;
	}
}

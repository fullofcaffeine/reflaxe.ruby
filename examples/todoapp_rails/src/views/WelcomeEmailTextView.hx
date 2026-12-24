package views;

import rails.action_view.HtmlNode;

@:railsTemplate("user_mailer/welcome.text.erb")
class WelcomeEmailTextView {
	public static function render(name:String, roleLabel:String):HtmlNode {
		return <>Welcome, ${name}!

Your RailsHx Todo account is ready. Your role is ${roleLabel}.
</>;
	}
}

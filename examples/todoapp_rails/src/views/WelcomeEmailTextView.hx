package views;

import rails.action_view.HtmlNode;
import views.WelcomeEmailHtmlView.WelcomeEmailLocals;

// Text part of the welcome mail, for mail clients that do not show HTML.
//
// Type safety: it uses the locals type of the HTML part, so the two parts
// cannot drift apart.
// Ruby/Rails output: `app/views/user_mailer/welcome.text.erb`.
@:railsTemplate("user_mailer/welcome.text.erb")
@:railsTemplateAst("render")
class WelcomeEmailTextView {
	public static function render(locals:WelcomeEmailLocals):HtmlNode {
		return <>Welcome, ${locals.name}!

Your RailsHx Todo account is ready. Your role is ${locals.roleLabel}.
</>;
	}
}

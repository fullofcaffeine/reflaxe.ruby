package views;

import rails.action_view.HtmlNode;

typedef WelcomeEmailLocals = {
	var name:String;
	var roleLabel:String;
}

// HTML part of the welcome mail.
//
// Demonstrates: a mail template is an ordinary HHX view with typed locals.
// Ruby/Rails output: `app/views/user_mailer/welcome.html.erb`, the path that
// `rails generate mailer` uses.
@:railsTemplate("user_mailer/welcome")
@:railsTemplateAst("render")
class WelcomeEmailHtmlView {
	public static function render(locals:WelcomeEmailLocals):HtmlNode {
		return <section>
			<h1>Welcome, ${locals.name}!</h1>
			<p>Your RailsHx Todo account is ready. Your role is <strong>${locals.roleLabel}</strong>.</p>
		</section>;
	}
}

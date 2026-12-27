package mailers;

import rails.action_view.Template;
import rails.macros.MailerMacro;
import views.PageViews;

@:railsMailer
class PageMailer extends rails.action_mailer.Base {
	public function exact() {
		return MailerMacro.mailHtml(this, {to: "a@b.example", subject: "s"}, Template.of(PageView), {name: "a"});
	}

	public function empty() {
		return MailerMacro.mailHtml(this, {to: "a@b.example", subject: "s"}, Template.of(EmptyView), {});
	}

	public function html() {
		return MailerMacro.mailHtml(this, {to: "a@b.example", subject: "s"}, Template.of(PageView), {name: "a", other: 1}); // warning: other
	}

	public function text() {
		var locals = {name: "a", other: 1};
		return MailerMacro.mailText(this, {to: "a@b.example", subject: "s"}, Template.of(PageView), locals); // warning: other
	}

	public function both() {
		return MailerMacro.mailMultipart(this, {to: "a@b.example", subject: "s"}, Template.of(PageView), {name: "a"}, Template.of(EmptyView),
			{one: 1}); // warning: one
	}
}

package mailers;

import rails.action_mailer.AttachmentValue;
import rails.action_mailer.MailLayout;
import rails.action_mailer.MessageDelivery;
import rails.action_view.Template;
import rails.active_support.EventName;
import rails.active_support.Notifications;
import rails.macros.MailerDsl.*;
import rails.macros.MailerMacro;
import views.WelcomeEmailHtmlView;
import views.WelcomeEmailTextView;
import views.WelcomeEmailView.WelcomeEmailLocals;

typedef WelcomeMailerParams = {
	var email:String;
	var name:String;
	var message:String;
}

/** The payload of the event that `UserMailer.instrumentAction` sends around a mail action. **/
typedef MailActionPayload = {
	var action:String;
}

// Typed ActionMailer fixture.
//
// Demonstrates: a Haxe-authored Rails mailer action that emits a normal
// `ActionMailer::Base` subclass and sends multipart mail through Rails'
// `mail(...) do |format| ... end` API.
// Type safety: `MailOptions` gives editor completion for common mail kwargs,
// accepts single or array recipient values through `MailAddress`, and rejects
// arbitrary object-shaped recipients unless `MailAddress.unchecked(...)` is used.
// `MailerMacro.mailMultipart(...)` checks the locals object against the
// `Template<WelcomeEmailLocals>` type before Ruby is generated.
// `Template.of(WelcomeEmailHtmlView)` reads the view's `render(locals)`
// parameter type (`haxe_ruby-jlqg.64`), so the ascription written at the call
// site is redundant and a mismatched one fails to compile. Removing it is
// tracked in `haxe_ruby-5ef1.26`.
// IntelliSense: editors should complete `mailMultipart`, `Template.of`, mail
// kwargs such as `to`/`from`/`subject`, and `WelcomeEmailLocals` fields.
// Ruby output: a Rails-native mailer with `mail(to:, from:, subject:)` and
// format-specific `render(template:, locals:)` calls. The templates themselves
// are generated as ordinary ERB under `app/views`.
// Attachments demonstrate both typed paths: a terse string body and Rails'
// hash/inline attachment form through `AttachmentValue.content(...)`.
//
// Lifecycle (haxe_ruby-5ef1.49): `static final lifecycle = { ... }` is the
// contextual DSL of controllers and jobs. `MailerDsl` checks each declaration
// at compile time and the compiler erases the field into Rails class macros:
// - `defaults({...})` takes the typed header options of `MailDefaults`
//   (`replyTo` lowers to `reply_to`); an unknown key, a value of the wrong
//   type, or a value that is not known at compile time fails to compile.
// - `beforeAction(attachTerms)` names a private instance method of this
//   mailer; a missing, public, static, or argument-taking method fails.
// - `aroundAction(instrumentAction, {only: [welcomeFromParams]})` takes the
//   mail action as a `@:rubyBlockArg` block, and `only` names a mail action.
// IntelliSense: editors complete `defaults`, `beforeAction`, `aroundAction`,
// the `MailDefaults` keys, and the method and action references.
// Ruby output: `default from: "team@example.test", reply_to: "..."`,
// `before_action :attach_terms`, and
// `around_action :instrument_action, only: [:welcome_from_params]`.

@:railsMailer
@:railsMailerParams(WelcomeMailerParams)
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		// Every message starts with these headers; `mail(...)` below sets no
		// `from` or `replyTo` of its own.
		defaults({from: "team@example.test", replyTo: "reply@example.test"});
		beforeAction(attachTerms);
		aroundAction(instrumentAction, {only: [welcomeFromParams]});
	};

	// `@:railsMailerParams` generates:
	// - `withParams(params:WelcomeMailerParams)`, a typed facade for Rails
	//   `UserMailer.with(...)`;
	// - `p.email` / `p.name` / `p.message`, typed param tokens that lower to
	//   `params[:email]`, etc. inside the generated Ruby mailer.
	public function welcome(email:String, name:String, message:String):Void {
		attachWelcomeFiles(name, message);
		var locals:WelcomeEmailLocals = {
			name: name,
			message: message,
			productName: "RailsHx"
		};
		MailerMacro.mailMultipart(this, {
			to: email,
			cc: ["ops@example.test"],
			subject: "Welcome to typed RailsHx mail",
			layout: MailLayout.none()
		},
			(Template.of(WelcomeEmailHtmlView) : Template<WelcomeEmailLocals>), locals, (Template.of(WelcomeEmailTextView) : Template<WelcomeEmailLocals>),
			locals);
	}

	public function welcomeFromParams():MessageDelivery {
		var email = param(UserMailer.p.email);
		var name = param(UserMailer.p.name);
		var message = param(UserMailer.p.message);
		attachWelcomeFiles(name, message);
		var locals:WelcomeEmailLocals = {
			name: name,
			message: message,
			productName: "RailsHx"
		};
		return MailerMacro.mailMultipart(this, {
			to: email,
			cc: ["ops@example.test"],
			subject: "Welcome to typed RailsHx parameterized mail",
			layout: MailLayout.none()
		},
			(Template.of(WelcomeEmailHtmlView) : Template<WelcomeEmailLocals>), locals, (Template.of(WelcomeEmailTextView) : Template<WelcomeEmailLocals>),
			locals);
	}

	// `before_action :attach_terms`: Rails runs this private method before each
	// mail action, so every message carries the file. Setup that would have
	// gone into a constructor belongs here: Rails creates the mailer object
	// itself, so constructor code never runs (RHX2029).
	function attachTerms():Void {
		attachments().add("terms.txt", "Typed RailsHx mail terms.");
	}

	/**
		`around_action :instrument_action`: Rails passes the mail action as the
		block, and `action()` lowers to the Ruby block call. The event lets a
		subscriber time the parameterized action (`only: [welcomeFromParams]`).
	**/
	@:rubyBlockArg
	function instrumentAction(action:Void->Void):Void {
		var event:EventName<MailActionPayload> = EventName.named("mail_action.user_mailer");
		Notifications.instrument(event, {action: actionName()}, () -> action());
	}

	// A private helper shared by both actions. The compiler emits it below a
	// Ruby `private` line, so it is not a mail action: Rails' action list
	// leaves it out, and `UserMailer.attach_welcome_files(...)` raises
	// NoMethodError instead of building a message from it.
	function attachWelcomeFiles(name:String, message:String):Void {
		attachments().add("welcome.txt", message);
		attachments().inlineAttachments().add("welcome.csv", AttachmentValue.content("name,message\n" + name + "," + message, {mimeType: "text/csv"}));
	}
}

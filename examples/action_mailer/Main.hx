import mailers.UserMailer;
import rails.active_job.Base;

// Rails example: ActionMailer with HHX templates and typed params.
//
// Demonstrates: `mailers/UserMailer.hx` emits a normal `ActionMailer::Base`
// subclass. `MailerMacro.mailMultipart(...)` checks the locals object against
// the `Template<WelcomeEmailLocals>` type that `Template.of` reads from the view.
// Mistake prevented: a mail template that reads a local the mailer did not
// pass.
// In plain Rails (general knowledge): the template raises when the mail
// renders. With `deliver_later`, that is inside a background job.
// Try it: in `UserMailer.welcome`, delete `productName: "RailsHx"` from
// `locals` -> Object requires field productName
// The `lifecycle` of `UserMailer` checks its callback references and typed
// `defaults` headers at compile time; try `replyToo` in place of `replyTo`
// -> [RHX2032] defaults has no header option "replyToo".
// Negative fixtures: `scripts/ci/action-mailer-smoke.js` (`invalid`,
// `invalidOptions`, `invalidAttachment`, `invalidParams`, `invalidPreview`,
// and the mailer lifecycle fixtures of `checkMailerLifecycle`).
// Note: `previews/UserMailerPreview.hx` is not imported here, because Rails
// loads a preview by path. `npm run test:examples-compile` and the snapshot
// test both add the `previews` package to the compile.
// Rails output: `app/mailers/user_mailer.rb` and
// `app/views/mailers/user_mailer/welcome.{html,text}.erb`.
class Main {
	static function main() {
		var mailer = new UserMailer();
		mailer.welcome("reader@example.test", "Ada", "Typed RailsHx mailers are ready.");
		var queuedDelivery:Base = UserMailer.withParams({
			email: "reader@example.test",
			name: "Ada",
			message: "Typed parameterized RailsHx mailers are ready."
		}).welcomeFromParams().deliverLater();
	}
}

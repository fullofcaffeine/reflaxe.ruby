package mailers;

// `ApplicationMailer` in `app/mailers/application_mailer.rb`: what the mailers
// of the app share. It needs no `@:railsMailer`.
class ApplicationMailer extends rails.action_mailer.Base {
	function sender():String {
		return "billing@example.test";
	}
}

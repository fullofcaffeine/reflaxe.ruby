package previews;

import mailers.UserMailer;
import models.User;
import rails.action_mailer.MessageDelivery;

// Typed mailer preview: open /rails/mailers/user_mailer/welcome in development.
//
// Type safety: the preview calls the mailer through `withParams`, so a new
// required mailer param fails the compile here too.
// Ruby/Rails output: `test/mailers/previews/user_mailer_preview.rb`.
@:railsMailerPreview
class UserMailerPreview extends rails.action_mailer.Preview {
	// The user is built, not saved, so a preview does not write to the database.
	public function welcome():MessageDelivery {
		return UserMailer.withParams({user: User.build({name: "Ada Lovelace", email: "ada@example.test", role: Member})}).welcome();
	}
}

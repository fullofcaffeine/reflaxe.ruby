package previews;

import mailers.UserMailer;
import models.User;
import rails.action_mailer.MessageDelivery;

// Open /rails/mailers/user_mailer/welcome in development.
@:railsMailerPreview
class UserMailerPreview extends rails.action_mailer.Preview {
	// The user is built, not saved, so a preview does not write to the database.
	public function welcome():MessageDelivery {
		return UserMailer.withParams({user: User.build({name: "Ada Lovelace", email: "ada@example.test", role: Member})}).welcome();
	}
}

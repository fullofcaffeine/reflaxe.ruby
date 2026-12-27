import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;

@:railsMailer
class NoteMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		aroundDeliver(check);
	};

	public function hello():MessageDelivery {
		return mail({to: "reader@example.test", subject: "Hello"});
	}

	function check():Void {}
}

class Main {
	static function main() {
		trace(NoteMailer != null);
	}
}

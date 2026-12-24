import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;

@:railsMailer
class NoteMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: sender});
	};

	public function hello():MessageDelivery {
		return mail({to: "reader@example.test", subject: "Hello"});
	}

	public function sender():String {
		return "a@example.test";
	}
}

class Main {
	static function main() {
		trace(NoteMailer != null);
	}
}

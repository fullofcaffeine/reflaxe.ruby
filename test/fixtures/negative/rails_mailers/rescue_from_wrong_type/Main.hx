import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;

@:railsMailer
class NoteMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		rescueFrom(rails.active_record.RecordNotFound, onStale);
	};

	public function hello():MessageDelivery {
		return mail({to: "reader@example.test", subject: "Hello"});
	}

	function onStale(error:rails.active_record.StaleObjectError):Void {}
}

class Main {
	static function main() {
		trace(NoteMailer != null);
	}
}

package mailers;

import rails.action_mailer.MessageDelivery;
import rails.macros.MailerDsl.*;

// Fixture for the `rails_mailer_lifecycle` snapshot case (haxe_ruby-5ef1.49).
//
// The canonical example (`examples/action_mailer`) shows the common shape and
// runs in Rails. This fixture pins the rest of the typed mailer lifecycle:
// every `MailDefaults` header option and its Rails name, list values, a
// `static inline final` constant, `afterAction` with `except`, a callback
// whose Ruby name comes from `@:native`, and `only` with two actions.
// `npm run test:action-mailer` owns the declarations that must not compile.
@:railsMailer
class DigestMailer extends rails.action_mailer.Base {
	static inline final SENDER = "digest@example.test";

	static final lifecycle = {
		defaults({
			from: SENDER,
			replyTo: ["support@example.test", "ops@example.test"],
			to: "readers@example.test",
			cc: ["audit@example.test"],
			bcc: "archive@example.test",
			subject: "Your digest",
			returnPath: "bounces@example.test",
			charset: "UTF-8",
			contentType: "text/plain",
			mimeVersion: "1.0",
			partsOrder: ["text/plain", "text/html"]
		});
		beforeAction(markDigest, {only: [daily, weekly]});
		afterAction(auditDigest, {except: [weekly]});
	};

	public function daily(email:String):MessageDelivery {
		return mail({to: email});
	}

	public function weekly(email:String):MessageDelivery {
		return mail({to: email, subject: "Your weekly digest"});
	}

	@:native("mark_digest!")
	function markDigest():Void {
		attachments().add("digest.txt", "digest");
	}

	function auditDigest():Void {}
}

import mailers.AlertMailer;
import mailers.DigestMailer;
import test_haxe.AlertMailerHaxeTest;

// Fixture entry point for the `rails_mailer_lifecycle` snapshot case
// (scripts/ci/snapshot-harness.js). The snapshot pins the `default` line and
// the callback class macros that the typed mailer lifecycle emits. Ruby
// output: `app/mailers/digest_mailer.rb` and `app/mailers/alert_mailer.rb`,
// and the Haxe-authored test, which `npm run test:action-mailer` runs in Rails.
@:rubyNoEmit
class Main {
	static function main() {
		var mailer:Class<DigestMailer> = DigestMailer;
		var alerts:Class<AlertMailer> = AlertMailer;
		var test:Class<AlertMailerHaxeTest> = AlertMailerHaxeTest;
		if (mailer == null || alerts == null || test == null) {
			throw "unreachable";
		}
	}
}

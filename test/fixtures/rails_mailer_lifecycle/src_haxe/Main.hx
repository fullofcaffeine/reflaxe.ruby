import mailers.DigestMailer;

// Fixture entry point for the `rails_mailer_lifecycle` snapshot case
// (scripts/ci/snapshot-harness.js). The snapshot pins the `default` line and
// the callback class macros that the typed mailer lifecycle emits. Ruby
// output: `app/mailers/digest_mailer.rb`.
@:rubyNoEmit
class Main {
	static function main() {
		var mailer:Class<DigestMailer> = DigestMailer;
		if (mailer == null) {
			throw "unreachable";
		}
	}
}

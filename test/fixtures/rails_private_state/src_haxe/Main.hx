import channels.TallyChannel;
import channels.TallyConnection;
import controllers.TallyController;
import jobs.TallyJob;
import mailers.TallyMailer;

// Fixture entry point for the `rails_private_state` and
// `rails_private_state_private_members` snapshot cases
// (scripts/ci/snapshot-harness.js): the instance variables of each kind of
// Rails artifact that Rails creates (haxe_ruby-fj0j.43). The snapshots pin the
// accessors below the Ruby `private` line (a channel, controller, or mailer;
// a job or connection only under -D reflaxe_ruby_private_members) and the
// `__send__` accesses on receivers that are not `self`.
// scripts/ci/lib/rails-private-state.js runs each artifact in the Rails
// runtime app of its lane.
@:rubyNoEmit
class Main {
	static function main() {
		var channel:Class<TallyChannel> = TallyChannel;
		var connection:Class<TallyConnection> = TallyConnection;
		var controller:Class<TallyController> = TallyController;
		var job:Class<TallyJob> = TallyJob;
		var mailer:Class<TallyMailer> = TallyMailer;
	}
}

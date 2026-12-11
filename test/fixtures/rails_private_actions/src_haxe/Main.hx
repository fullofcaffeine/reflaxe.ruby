import controllers.ReportsController;
import support.ReportLabels;

// Fixture entry point for the `rails_private_actions` snapshot case
// (scripts/ci/snapshot-harness.js). The snapshots pin the `private` section of
// the controller and the `__send__` calls of the receivers that are not
// `self`. Ruby output: `app/controllers/reports_controller.rb` and
// `app/lib/railshx/generated/support/report_labels.rb`.
@:rubyNoEmit
class Main {
	static function main() {
		var controller:ReportsController = null;
		if (controller != null) {
			Sys.println(ReportsController.summaryOf(controller));
			Sys.println(ReportLabels.heading(controller));
		}
	}
}

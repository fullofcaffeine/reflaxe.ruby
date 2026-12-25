package jobs;

@:railsJob
class CountNotesJob extends rails.active_job.Base {
	public function perform(size:Int):Void {
		for (index in 0...size) {
			if (index == 1) {
				throw "job"; // raise:job
			}
		}
	}
}

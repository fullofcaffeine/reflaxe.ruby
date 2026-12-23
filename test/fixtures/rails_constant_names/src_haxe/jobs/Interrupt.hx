package jobs;

// `__init__` in a Rails artifact: it runs when Rails loads the job class.
@:railsJob
class Interrupt extends rails.active_job.Base {
	public static var label:String;

	static function __init__():Void {
		label = "class init: Interrupt job";
	}

	public function perform():Void {}
}

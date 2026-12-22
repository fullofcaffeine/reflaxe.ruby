package jobs;

// Fixture: the instance variables of a job (haxe_ruby-fj0j.43).
//
// ActiveJob runs no job method by name for a client, so a job keeps the public
// `attr_accessor :total` of earlier releases (1.x: Ruby callers may use it).
// Under the opt-in -D reflaxe_ruby_private_members the accessor is below the
// Ruby `private` line, and the static method `totalOf` reads it on another job
// object through `job.__send__(:total)`. `perform` and the private method
// `addBonus` use it on `self` in both forms. The methods of a job keep their
// Ruby visibility, so `addBonus` stays public in Ruby.
@:railsJob
class TallyJob extends rails.active_job.Base {
	var total:Int;

	public function perform(amount:Int):Int {
		total = amount;
		addBonus();
		return total;
	}

	public static function totalOf(job:TallyJob):Int {
		return job.total;
	}

	function addBonus():Void {
		total += 1;
	}
}

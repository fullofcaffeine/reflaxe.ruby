package report;

/** A class with the name of its package. **/
class Report {
	static var made = 0;

	public final id:Int;

	public function new() {
		id = ++made;
	}

	public static function next():Report {
		return new Report();
	}
}

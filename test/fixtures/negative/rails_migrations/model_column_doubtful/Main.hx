import rails.migration.Migration;

// These migrations can have run, so each column stays as it was, with a warning.

@:railsModel("visits")
class Visit extends rails.active_record.Base<Visit> {
	/** A `time` column stores no word. **/
	@:railsColumn
	public var part:Time;

	/** Only PostgreSQL has a `money` column. **/
	@:railsColumn
	public var price:Money;

	/** The pgvector gem adds `t.vector`. **/
	@:railsColumn
	public var embedding:Vector;

	/** `t.time` keeps the hour and loses the day. **/
	@:railsColumn
	public var startedAt:Null<ruby.Time>;

	@:railsColumn({dbType: "text"})
	public var note:MaybeNote;

	@:railsColumn({dbType: "string", defaultValue: Open})
	public var state:VisitState;

	@:railsColumn({dbType: "string", defaultValue: "opened"})
	public var lastState:VisitState;

	@:railsColumn({precision: 10, scale: 2})
	public var paid:Float;
}

enum abstract Time(String) {
	var Morning = "morning";
}

enum abstract VisitState(String) {
	var Open = "open";
	var Done = "done";
}

typedef Money = Float;
typedef Vector = Array<Float>;
typedef MaybeNote = Null<String>;

@:railsMigration({timestamp: "20260101000001", className: "CreateVisits", models: ["Main.Visit"]})
class CreateVisits extends Migration {}

class Main {
	static function main() {}
}

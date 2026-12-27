import rails.migration.Migration;

// Without dbType, the migration of this column always failed. So a wrong default is an error.

@:railsModel("cards")
class Card extends rails.active_record.Base<Card> {
	@:railsColumn({defaultValue: "opened"})
	public var state:CardState;
}

enum abstract CardState(String) {
	var Open = "open";
	var Done = "done";
}

@:railsMigration({timestamp: "20260101000001", className: "CreateCards", models: ["Main.Card"]})
class CreateCards extends Migration {}

class Main {
	static function main() {}
}

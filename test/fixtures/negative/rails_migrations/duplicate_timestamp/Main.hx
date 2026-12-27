import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000006",
	className: "BadDuplicateTimestampA",
	models: ["models.User"]
})
class BadDuplicateTimestampA extends Migration {}

@:railsMigration({
	timestamp: "20260101000006",
	className: "BadDuplicateTimestampB",
	models: ["models.Todo"]
})
class BadDuplicateTimestampB extends Migration {}

class Main {
	static function main() {}
}

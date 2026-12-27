import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000002",
	className: "BadDuplicateFile",
	models: ["models.User"]
})
class BadDuplicateFileA extends Migration {}

@:railsMigration({
	timestamp: "20260101000002",
	className: "BadDuplicateFile",
	models: ["models.Todo"]
})
class BadDuplicateFileB extends Migration {}

class Main {
	static function main() {}
}

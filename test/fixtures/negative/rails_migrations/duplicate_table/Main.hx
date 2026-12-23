import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000001",
	className: "BadDuplicateTable",
	models: ["models.User", "models.User"]
})
class BadDuplicateTable extends Migration {}

class Main {
	static function main() {}
}

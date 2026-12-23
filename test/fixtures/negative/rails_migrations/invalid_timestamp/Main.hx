import rails.migration.Migration;

@:railsMigration({
	timestamp: "tomorrow",
	className: "BadTimestampMigration",
	models: ["models.User"]
})
class BadTimestampMigration extends Migration {}

class Main {
	static function main() {}
}

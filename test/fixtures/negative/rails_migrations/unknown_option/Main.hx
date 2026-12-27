import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000004",
	className: "BadUnknownOptionMigration",
	models: ["models.User"],
	magic: true
})
class BadUnknownOptionMigration extends Migration {}

class Main {
	static function main() {}
}

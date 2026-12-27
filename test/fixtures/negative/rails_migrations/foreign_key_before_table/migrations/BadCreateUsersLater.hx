package migrations;

import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000008",
	className: "BadCreateUsersLater",
	models: ["models.LateUser"]
})
class BadCreateUsersLater extends Migration {}

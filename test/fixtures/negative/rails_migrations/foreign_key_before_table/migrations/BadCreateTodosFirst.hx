package migrations;

import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000007",
	className: "BadCreateTodosFirst",
	models: ["models.EarlyTodo"]
})
class BadCreateTodosFirst extends Migration {}

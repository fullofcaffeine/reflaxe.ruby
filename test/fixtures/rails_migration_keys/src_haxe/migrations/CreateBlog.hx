package migrations;

import rails.migration.Migration;

// The tables come from the models. `papers` and `billing_accounts` come after
// `posts`, so their foreign keys are added after the tables.
@:railsMigration({
	timestamp: "20260401000000",
	className: "CreateBlog",
	version: "7.1",
	models: ["models.User", "models.Post", "models.Paper", "billing.Account"]
})
class CreateBlog extends Migration {}

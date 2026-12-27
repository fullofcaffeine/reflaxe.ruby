import rails.active_record.Base;
import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsModel("visits")
class Visit extends Base<Visit> {
	@:railsColumn({dbType: "date", defaultValue: "CURRENT_DATE"}) public var seenOn:String;
}

@:railsMigration({timestamp: "20260101000009", className: "CreateVisits", models: ["Main.Visit"]})
class CreateVisits extends Migration {
	static final operations:Array<MigrationOperation> = [];
}

class Main {
	static function main() {}
}

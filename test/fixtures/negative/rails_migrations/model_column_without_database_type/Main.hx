import rails.migration.Migration;

@:railsModel("files")
class StoredFile extends rails.active_record.Base<StoredFile> {
	@:railsColumn
	public var size:haxe.Int64;
}

@:railsMigration({timestamp: "20260101000001", className: "CreateFiles", models: ["Main.StoredFile"]})
class CreateFiles extends Migration {}

class Main {
	static function main() {}
}

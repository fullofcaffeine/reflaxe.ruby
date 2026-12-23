import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Tables that a migration creates from the models of today. A line that ends
// with a diagnostic code gives that warning; no other line gives one.

@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn({unique: true}) // RHX2060
	public var code:String;

	/** A later migration adds the column, but not its unique index. **/
	@:railsColumn({index: true, unique: true}) // RHX2060
	public var token:Null<String>;

	@:railsColumn({index: true, unique: true})
	public var slug:String;

	/** A later migration adds the unique index. **/
	@:railsColumn({unique: true})
	public var number:Int;

	/** SQL adds the unique index. **/
	@:railsColumn({unique: true})
	public var email:String;
}

@:railsMigration({timestamp: "20260905000001", className: "CreateNotes", models: ["Main.Note"]})
class CreateNotes extends Migration {}

@:railsMigration({timestamp: "20260905000002", className: "ChangeNotes"})
class ChangeNotes extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("notes", "token", StringColumn({})),
		AddIndex("notes", "number", {unique: true}),
		ExecuteSql("CREATE UNIQUE INDEX notes_email ON notes (lower(email))", "DROP INDEX notes_email"),
		RemoveColumnWithType("notes", "old_title", StringColumn({})), // RHX2061
		Reversible([RenameColumn("notes", "label", "caption")], []), // RHX2061
		Reversible([RemoveColumnIfExists("notes", "older_title")], []),
		AddColumn("notes", "draft", BooleanColumn({})),
		RemoveColumnWithType("notes", "draft", BooleanColumn({})),
		RemoveColumnWithType("others", "old_title", StringColumn({})),
		ExecuteSql("ALTER TABLE notes ADD COLUMN by_sql varchar", "ALTER TABLE notes DROP COLUMN by_sql"),
		RemoveColumnWithType("notes", "by_sql", StringColumn({}))
	];
}

class Main {
	static function main() {}
}

import rails.ActiveRecord.BelongsTo;
import rails.migration.Migration;
import rails.migration.MigrationOperation;

// An app that grew: `CreateTodos` made the table from the model, and later
// migrations added columns that the model of today also has.

@:railsModel("users")
class User extends rails.active_record.Base<User> {
	@:railsColumn
	public var name:String;
}

@:railsModel("todos")
@:railsTimestamps
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({index: true})
	public var title:String;

	/** A later migration adds the column and its index. **/
	@:railsColumn({index: true})
	public var status:Null<String>;

	/** A later migration adds only the index. **/
	@:railsColumn({index: true, unique: true})
	public var code:Null<String>;

	/** Later migrations add these keys, and `CreateUsers` runs after `CreateTodos`. **/
	@:railsColumn
	public var userId:Null<Int>;

	@:belongsTo({optional: true})
	public var user:BelongsTo<User>;

	@:railsColumn
	public var reviewerId:Null<Int>;

	@:belongsTo({optional: true})
	public var reviewer:BelongsTo<User>;

	/** `IfNotExists` accepts the column of the create migration. **/
	@:railsColumn
	public var note:Null<String>;

	/** An earlier migration removes the column, so both migrations need it. **/
	@:railsColumn
	public var rank:Null<Int>;
}

@:railsMigration({timestamp: "20260906000001", className: "CreateTodos", models: ["Main.Todo"]})
class CreateTodos extends Migration {}

@:railsMigration({timestamp: "20260906000002", className: "CreateUsers", models: ["Main.User"]})
class CreateUsers extends Migration {}

@:railsMigration({timestamp: "20260906000003", className: "GrowTodos", knownModels: ["Main.Todo", "Main.User"]})
class GrowTodos extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("todos", "status", StringColumn({})),
		AddIndex("todos", "status", {}),
		AddIndex("todos", "code", {
			unique: true
		}),
		AddReference("todos", "user", {foreignKey: true}),
		AddColumnIfNotExists("todos", "note", StringColumn({})),
		AddTimestamps("todos", {nullable: true})
	];
}

@:railsMigration({timestamp: "20260906000004", className: "ReviewTodos", knownModels: ["Main.Todo", "Main.User"]})
class ReviewTodos extends Migration {
	static final operations:Array<MigrationOperation> = [
		ChangeTable("todos", {columns: [Reference("reviewer", {foreignKeyToTable: "users"})]}),
		RemoveColumnWithType("todos", "rank", IntegerColumn({})),
		AddColumn("todos", "rank", IntegerColumn({}))
	];
}

@:railsMigration({timestamp: "20260906000005", className: "CreateAudits", models: ["models.Audit"]})
class CreateAudits extends Migration {}

class Main {
	/** Uses the type of `Audit.seenAt`, so Haxe gives it its Ruby name before the migration is written. **/
	static function year(time:rails.active_support.TimeWithZone):Int {
		return time.year();
	}

	static function main() {
		Sys.println(new legacy.Code("1").shown());
	}
}

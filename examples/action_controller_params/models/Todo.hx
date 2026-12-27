package models;

// The columns that `TodosController.create` permits. RailsHx builds
// `Todo.f.title`, `Todo.f.isCompleted` and `Todo.railsParamKey` from them.
@:railsModel("todos")
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;

	@:railsColumn
	public var isCompleted:Bool;
}

package models;

@:railsModel("tasks")
class Task extends rails.active_record.Base<Task> {
	@:railsColumn
	public var name:String;

	@:railsColumn({
		dbType: "decimal",
		precision: 6,
		scale: 2,
		nullable: true
	})
	public var estimate:Null<Float>;

	@:railsColumn
	public var projectId:Int;

	@:railsColumn
	public var ownerId:Int;

	@:belongsTo({inverseOf: "tasks"})
	public var project:rails.ActiveRecord.BelongsTo<Project>;

	@:belongsTo({className: "Person", foreignKey: "ownerId"})
	public var owner:rails.ActiveRecord.BelongsTo<Person>;
}

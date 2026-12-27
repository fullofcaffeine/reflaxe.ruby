package models;

import rails.active_support.TimeWithZone;
import shared.ProjectJson.StepJson;
import shared.Stage;

@:railsModel("projects")
class Project extends rails.active_record.Base<Project> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;

	@:railsColumn
	public var stage:Stage;

	@:railsColumn({dbType: "decimal", precision: 10, scale: 2})
	public var budget:Float;

	@:railsColumn({nullable: true})
	public var dueOn:Null<ruby.Date>;

	@:railsColumn({nullable: true})
	public var openedAt:Null<TimeWithZone>;

	@:railsColumn({dbType: "json"})
	public var steps:Array<StepJson>;

	@:railsColumn({nullable: true})
	public var leadId:Null<Int>;

	@:belongsTo({optional: true, className: "Person", foreignKey: "leadId"})
	public var lead:rails.ActiveRecord.BelongsTo<Person>;

	@:hasMany({inverseOf: "project"})
	public var tasks:rails.ActiveRecord.HasMany<Task>;

	@:validates({presence: true})
	public var titleValidation:rails.ActiveRecord.Validation<String>;

	public function isLate():Bool {
		return dueOn != null && dueOn.year() < 2026;
	}
}

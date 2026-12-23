package models;

@:railsModel("processes")
class Process extends rails.active_record.Base<Process> {
	@:railsColumn public var title:String;
	@:hasMany public var steps:rails.ActiveRecord.HasMany<models.process.Step>;

	public static function label():String
		return "process model";
}

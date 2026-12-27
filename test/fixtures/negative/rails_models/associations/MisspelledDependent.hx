import models.Todo;

@:railsModel("misspelled_dependent")
class MisspelledDependent extends rails.active_record.Base<MisspelledDependent> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	@:hasMany({dependent: "destory"})
	public var todos:rails.ActiveRecord.HasMany<Todo>;
}

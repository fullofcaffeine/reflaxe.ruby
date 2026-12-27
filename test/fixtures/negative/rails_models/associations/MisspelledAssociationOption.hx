import models.Todo;

@:railsModel("misspelled_association_option")
class MisspelledAssociationOption extends rails.active_record.Base<MisspelledAssociationOption> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:hasMany({inversOf: "user"})
	public var todos:rails.ActiveRecord.HasMany<Todo>;
}

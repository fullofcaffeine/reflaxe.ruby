package models;

@:railsModel("tags")
class Tag extends rails.active_record.Base<Tag> {
	@:railsColumn({index: true, unique: true})
	public var name:String;
}

package models;

@:railsModel("ghosts")
extern class Ghost extends rails.active_record.Base<Ghost> {
	@:railsColumn({nullable: false})
	public var name:String;
}

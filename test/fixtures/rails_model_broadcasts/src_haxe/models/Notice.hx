package models;

/** The page of a notice shows its changes. The list `notices` shows new ones. **/
@:railsModel("notices")
@:broadcastsRefreshes
class Notice extends rails.active_record.Base<Notice> {
	@:railsColumn({nullable: false})
	public var text:String;
}

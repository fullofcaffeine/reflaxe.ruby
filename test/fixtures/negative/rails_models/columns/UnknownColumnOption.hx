@:railsModel("unknown_column_option")
class UnknownColumnOption extends rails.active_record.Base<UnknownColumnOption> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:railsColumn({nulable: true})
	public var notes:String;
}

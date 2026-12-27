import rails.active_record.Base;

@:railsModel("boards")
class Board extends Base<Board> {
	@:railsColumn public var title:String;
}

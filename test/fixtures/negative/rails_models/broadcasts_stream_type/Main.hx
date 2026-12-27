import rails.active_record.Base;
import rails.turbo.StreamName;

@:railsModel("notes")
class Note extends Base<Note> {
	@:railsColumn public var title:String;

	/** Turbo would send to this text, but no typed page can listen to it. **/
	@:broadcastsRefreshes
	function wrongType():String
		return "notes";

	@:broadcastsRefreshes
	function inferred()
		return StreamName.record(this);
}

class Main {
	static function main() {}
}

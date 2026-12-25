import rails.action_view.HtmlNode;

@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn
	public var title:String;
}

@:railsTemplate("notes/show")
class ShowView {
	public static function render(note:Note):HtmlNode {
		return <cache key=${["note", note]}>${note.title}</cache>;
	}
}

class Main {
	static function main() {
		var view:Class<ShowView> = null;
	}
}

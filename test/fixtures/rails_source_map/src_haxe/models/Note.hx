package models;

@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn
	public var title:String;

	public function check():Bool {
		if (title != "") {
			throw "model"; // raise:model
		}
		return true;
	}

	public function broken():String {
		throw "view " + title; // raise:view raise:mailer raise:test
	}
}

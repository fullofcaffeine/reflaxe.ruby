package models;

/**
	Scopes with default and optional arguments, and scope bodies of more than
	one statement (haxe_ruby-jlqg.36). `runtime.rb` calls them from Ruby and
	through `ScopeReads`; the snapshot `rails_scope_arguments` shows their Ruby.
**/
@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn
	public var id:Int;

	@:railsColumn
	public var title:String;

	@:railsColumn
	public var stars:Int;

	@:railsDefaultScope
	public static function visible() {
		var hidden = "hidden";
		return Note.whereNot({title: hidden});
	}

	@:railsScope
	public static function recent(count:Null<Int> = 2) {
		return Note.order(Note.f.id.desc()).limit(count);
	}

	@:railsScope
	public static function titled(?title:String) {
		return title == null ? Note.all() : Note.where({title: title});
	}

	@:railsScope
	public static function marked(title:String, suffix:String = "|b", ?stars:Int) {
		var full = title + suffix;
		if (stars == null) {
			return Note.where({title: full});
		}
		return Note.where({title: full, stars: stars});
	}

	@:railsScope
	public static function starred(stars:Int) {
		return Note.where({stars: stars});
	}
}

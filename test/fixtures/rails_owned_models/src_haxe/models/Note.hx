package models;

import rails.ActiveRecord.BelongsTo;

interface Subject {}

@:railsModel("notes")
extern class Note extends rails.active_record.Base<Note> {
	@:railsColumn
	public var subjectId:Null<Int>;

	@:railsColumn
	public var subjectType:Null<String>;

	@:belongsTo({polymorphic: true, optional: true})
	public var subject:BelongsTo<Subject>;
}

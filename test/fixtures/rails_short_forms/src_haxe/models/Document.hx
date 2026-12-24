package models;

import rails.active_record.ModelErrors.errors;

// The key is a UUID, so `find` takes the route param as it is.
@:railsModel("documents")
class Document extends rails.active_record.Base<Document> {
	@:railsColumn({primaryKey: true, dbType: "uuid"})
	public var id:String;

	@:railsColumn
	public var title:String;

	@:railsColumn
	public var pageCount:Int;

	@:railsColumn({dbType: "bigint"})
	public var folderId:Int;

	@:belongsTo({optional: false, foreignKey: "folderId", inverseOf: "documents"})
	public var folder:rails.ActiveRecord.BelongsTo<Folder>;

	@:validate
	function checkPageCount():Void {
		if (pageCount < 1) {
			errors(this).add(Document.f.pageCount, "must be positive");
		}
	}
}

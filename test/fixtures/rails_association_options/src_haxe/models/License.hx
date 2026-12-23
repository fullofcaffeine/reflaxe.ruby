package models;

import rails.ActiveRecord.BelongsTo;

@:railsModel("licenses")
@:railsTimestamps
class License extends rails.active_record.Base<License> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var photoId:Int;

	@:belongsTo
	public var photo:BelongsTo<Photo>;
}

package models;

import rails.ActiveRecord.HasMany;
import rails.ActiveRecord.HasOne;

@:railsModel("photos")
@:railsTimestamps
class Photo extends rails.active_record.Base<Photo> implements Commentable {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;

	@:railsColumn({defaultValue: 0})
	public var commentsCount:Int;

	@:hasMany({as: "commentable", inverseOf: "commentable"})
	public var comments:HasMany<Comment>;

	@:hasOne({touch: true})
	public var license:HasOne<License>;
}

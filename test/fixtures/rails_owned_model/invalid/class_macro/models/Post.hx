package models;

import rails.ActiveRecord.HasMany;

// The class macro has no file to go to: Rails owns `app/models/post.rb`.
@:railsModel("posts")
@:railsTimestamps
@:railsClassMacro("acts_as_list", ["position"])
extern class Post extends rails.active_record.Base<Post> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false})
	public var title:String;

	@:railsColumn({dbType: "text"})
	public var body:Null<String>;

	@:railsColumn({nullable: false, defaultValue: false})
	public var isPublished:Bool;

	// Declares the association that `app/models/post.rb` already has, so
	// `Post.a.comments` and `post.comments` are typed.
	@:hasMany({inverseOf: "post"})
	public var comments:HasMany<Comment>;

	// A method that the Ruby class defines. A Rails-owned model declares the
	// signature only; a body would be a compile error.
	public function headline():String;
}

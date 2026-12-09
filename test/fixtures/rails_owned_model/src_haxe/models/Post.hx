package models;

import rails.ActiveRecord.HasMany;

// Rails-owned model contract, in the form `hxruby:adopt --schema --models Post`
// writes when `app/models/post.rb` exists.
//
// `extern` is the Haxe keyword for "this class exists in the target; Haxe only
// declares its shape". Together with `@:railsModel` it gives the typed columns,
// `Post.f.*` field refs, `Relation<Post>` queries, and association refs of a
// RailsHx model, and emits no Ruby.
// Type safety: an unknown column or a wrong value type is a Haxe compile error.
// IntelliSense: editors should complete `Post.f.title`, `Post.a.comments`,
// `Post.where({...})` criteria fields, and `post.headline()`.
@:railsModel("posts")
@:railsTimestamps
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

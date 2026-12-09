package models;

// Negative fixture for scripts/ci/rails-owned-model-smoke.js. This file replaces
// the same module of ../../src_haxe and must not compile.
// Expected: a validation needs an emitted model; the diagnostic names the Rails-owned mode.
@:railsModel("posts")
extern class Post extends rails.active_record.Base<Post> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false})
	public var title:String;

	@:railsColumn({nullable: false, defaultValue: false})
	public var isPublished:Bool;

	@:hasMany({inverseOf: "post"})
	public var comments:rails.ActiveRecord.HasMany<Comment>;

	public function headline():String;

	@:validates("title", {presence: true})
	public var titleValidation:rails.ActiveRecord.Validation<String>;
}

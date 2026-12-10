package models;

// The routing DSL can derive the Rails resource name from typed model metadata,
// so app code writes `resources(Post, ...)` instead of repeating "posts".
// The declared column types the model's query criteria: without one,
// `Post.where(...)` would accept any field (warning RHX2017).
@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn public var title:String;
}

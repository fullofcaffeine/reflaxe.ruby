package models;

@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn
	public var title:String;
}

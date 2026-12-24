import models.User;
import rails.active_record.ModelErrors.errors;

@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn
	public var title:String;

	@:validate
	function checkTitle():Void {
		errors(this).add(Post.f.titel, "is a typo");
		errors(this).add(User.f.email, "is a field of another model");
		errors(this).add("title", "is text");
	}
}

class Main {
	static function main() {}
}

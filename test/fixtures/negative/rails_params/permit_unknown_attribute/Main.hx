import rails.macros.ControllerDsl.*;

@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn
	public var title:String;

	@:railsColumn
	public var isDone:Bool;

	@:railsExternalAttribute
	public var password:String;
}

@:railsController
class PostsController extends rails.action_controller.Base {
	public function create() {
		// Correct: a column, a column with two words, and a name that a gem owns.
		Post.create(permit(Post, [title, isDone, password]));
		Post.create(permit(Post, [titel]));
	}

	public function update() {
		Post.create(permit(Post, ["title"]));
	}

	public function destroy() {
		Post.create(permit(String, [title]));
	}
}

class Main {
	static function main() {}
}

import models.Post;

class Main {
	static function main() {
		// The key of `Post` is an Int. A route segment converts, other text does not.
		Post.find("7");
	}
}

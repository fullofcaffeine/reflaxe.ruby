import models.Author;
import models.Book;
import models.Ghost;
import models.Note;
import models.Shelf;

// Models that Ruby owns. `Author`, `Note` and `Shelf` say the truth about
// `rails/app/models`, and `Book` and `Ghost` do not. Haxe cannot know that, and
// `rake hxruby:models` reports it: scripts/ci/rails-owned-models.js.
@:rubyNoEmit
class Main {
	static function main() {
		var kept:Array<Class<Any>> = [Author, Book, Ghost, Note, Shelf];
		Sys.println(kept.length);
	}
}

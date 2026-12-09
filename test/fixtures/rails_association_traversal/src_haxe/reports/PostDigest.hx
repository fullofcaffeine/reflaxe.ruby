package reports;

import models.Author;
import models.Post;

// Haxe `for` loops over a relation, in plain (non-controller) code.
//
// `author.posts` is a `rails.active_record.Relation`, which is marked
// `@:rubyEnumerable`. Each loop below emits `relation.each do |post|`, or
// `relation.map { |post| ... }` for the comprehension. Haxe `continue`,
// `break` and `return` become Ruby `next`, `break` and `return` in the block.
// Type safety: `post` is a `Post`, so `post.title` is checked and completes.
// `runtime.rb` runs this class against SQLite when Rails is available.
class PostDigest {
	/** `continue`: the titles of every post of `author` except `skipped`. **/
	public static function otherTitles(author:Author, skipped:Post):Array<String> {
		var titles:Array<String> = [];
		for (post in author.posts.order(Post.f.id.asc())) {
			if (post.id == skipped.id) {
				continue;
			}
			titles.push(post.title);
		}
		return titles;
	}

	/** `break`: the titles that come before the first unpublished post. **/
	public static function titlesBeforeFirstDraft(author:Author):Array<String> {
		var titles:Array<String> = [];
		for (post in author.posts.order(Post.f.id.asc())) {
			if (!post.isPublished) {
				break;
			}
			titles.push(post.title);
		}
		return titles;
	}

	/** `return` from inside the loop leaves the method. **/
	public static function firstDraft(author:Author):Null<Post> {
		for (post in author.posts.order(Post.f.id.asc())) {
			if (!post.isPublished) {
				return post;
			}
		}
		return null;
	}

	/** A comprehension that only collects one value for each row is a `map`. **/
	public static function titles(author:Author):Array<String> {
		return [for (post in author.posts.order(Post.f.id.asc())) post.title];
	}

	/** Each pass has its own `post`, so each closure reads its own row. **/
	public static function titleReaders(author:Author):Array<() -> String> {
		var readers:Array<() -> String> = [];
		for (post in author.posts.order(Post.f.id.asc())) {
			var prefix = post.isPublished ? "" : "draft: ";
			readers.push(() -> prefix + post.title);
		}
		return readers;
	}
}

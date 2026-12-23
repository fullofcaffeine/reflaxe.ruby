package reports;

import models.Author;
import models.Comment;
import models.Commentable;
import models.Photo;
import models.Post;

/** Queries over the association options. `runtime.rb` runs them against a database. **/
class CommentDigest {
	/** The target record itself is a typed attribute, so the id and the type cannot disagree. **/
	public static function add(target:Commentable, body:String):Comment {
		return Comment.create({commentable: target, body: body});
	}

	/** The target record is also a typed criteria value. **/
	public static function countFor(target:Commentable):Int {
		return Comment.where({commentable: target}).count();
	}

	/** Every target has a title. `includes` loads each target model with one query. **/
	public static function titles():Array<String> {
		return [
			for (comment in Comment.includes(Comment.a.commentable).order(Comment.f.id.asc()))
				comment.commentable.title
		];
	}

	/** `Std.downcast` reaches the members of one target model. **/
	public static function authorHandle(comment:Comment):Null<String> {
		var post = Std.downcast(comment.commentable, Post);
		return post == null ? null : post.author.handle;
	}

	public static function move(comment:Comment, photo:Photo):Bool {
		return comment.update({commentable: photo});
	}

	/** With `counterCache` on `posts`, `size()` reads the counter column and runs no query. **/
	public static function postCount(author:Author):Int {
		return author.posts.size();
	}

	public static function commentBodies(author:Author):Array<String> {
		return author.comments.order(Comment.f.id.asc()).pluck(Comment.f.body);
	}
}

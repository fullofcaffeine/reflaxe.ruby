package models;

import rails.ActiveRecord.HasMany;

// The closed set of targets of `Comment.commentable`: a model is in the set
// when it implements this interface. The members are those that Haxe code can
// read without knowing which model a comment belongs to.
// Ruby output: none. `@:rubyNoEmit` keeps the interface in Haxe.
@:rubyNoEmit
interface Commentable {
	public var id:Int;
	public var title:String;
	public var comments:HasMany<Comment>;
}

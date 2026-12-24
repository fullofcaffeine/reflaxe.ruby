package models;

@:railsModel("chat_messages")
@:railsTimestamps
class ChatMessage extends rails.active_record.Base<ChatMessage> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({dbType: "text"})
	public var body:String;

	@:railsColumn({index: true})
	public var userId:Int;

	@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "chatMessages"})
	public var user:rails.ActiveRecord.BelongsTo<User>;

	@:validates({presence: true})
	public var bodyValidation:rails.ActiveRecord.Validation<String>;

	@:beforeValidation
	public function normalizeBody():Void {
		if (body != null) {
			body = StringTools.trim(body);
		}
	}

	// Each row shows the name of its author, so the users come with one query.
	// Try it: `includes(User.a.todos)` fails the compile, because that
	// association belongs to another model.
	public static function latest() {
		return ChatMessage.includes(ChatMessage.a.user).order(ChatMessage.f.id.desc()).limit(6);
	}
}

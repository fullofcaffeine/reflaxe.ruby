package models;

import app.auth.UserAuth;
import devisehx.model.DeviseModule.*;
import devisehx.model.DeviseResource;
import jobs.SendWelcomeEmailJob;
import rails.active_record.Order;
import rails.active_record.Projection;

@:railsModel("users")
@:railsTimestamps
@:devise(UserAuth.scope, [databaseAuthenticatable, validatable])
class User extends rails.active_record.Base<User> implements DeviseResource<User> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true})
	public var name:String;

	@:railsColumn({index: true})
	public var email:String;

	@:railsColumn({dbType: "string", nullable: false, defaultValue: ""})
	public var encryptedPassword:String;

	@:railsColumn({index: true, defaultValue: "member"})
	@:railsEnum({validate: true})
	public var role:Role;

	// Devise owns the two password attributes. They have no column.
	@:railsExternalAttribute
	public var password:String;

	@:native("password_confirmation")
	@:railsExternalAttribute
	public var passwordConfirmation:String;

	@:hasMany({dependent: "destroy", inverseOf: "user"})
	public var todos:rails.ActiveRecord.HasMany<Todo>;

	@:hasMany({dependent: "destroy", inverseOf: "user"})
	public var chatMessages:rails.ActiveRecord.HasMany<ChatMessage>;

	@:validates({presence: true, length: {minimum: 2}})
	public var nameValidation:rails.ActiveRecord.Validation<String>;

	@:validates("name", {exclusion: {within: ["admin", "root", "system"]}})
	public var reservedNameValidation:rails.ActiveRecord.Validation<String>;

	@:validates({presence: true, uniqueness: true, format: {with: ~/^[^@]+@[^@]+$/}})
	public var emailValidation:rails.ActiveRecord.Validation<String>;

	// After the commit, so the worker can load the user.

	@:railsCallback("after_create_commit")
	function sendWelcomeEmail():Void {
		SendWelcomeEmailJob.performLater(this);
	}

	public function roleLabel():String {
		return switch (role) {
			case Member: "Member";
			case Admin: "Admin";
			case Maintainer: "Maintainer";
			case Guest: "Guest";
		}
	}

	public static inline function roleOptions() {
		return [
			{label: "Member", value: Role.Member.toString()},
			{label: "Maintainer", value: Role.Maintainer.toString()},
			{label: "Admin", value: Role.Admin.toString()},
			{label: "Guest", value: Role.Guest.toString()}
		];
	}

	public function canManageUsers():Bool {
		return role == Admin;
	}

	// One line for each user with open todos, the most todos first.
	//
	// Try it: delete `.joins(User.a.todos)`. Haxe stops with "Todo is not
	// joined: add `.joins(User.a.todos)` to the source". Rails raises
	// `StatementInvalid` when the query runs.
	public static function openWork():Array<String> {
		var rows = Projection.group(User.joins(User.a.todos)
			.where({todos: {isCompleted: false}})
			.order(Order.many([Order.joined(User.a.todos, Todo.f.id.count().desc()), User.f.name.asc()])),
			[User.f.id, User.f.name], {
				name: User.f.name,
				open: Todo.f.id.count()
			});
		return [for (row in rows) row.name + ": " + row.open + " open"];
	}

	public function initials():String {
		var trimmed = StringTools.trim(name);
		return trimmed == "" ? "?" : trimmed.substr(0, 1).toUpperCase();
	}
}

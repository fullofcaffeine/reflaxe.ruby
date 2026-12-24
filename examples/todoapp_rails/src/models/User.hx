package models;

import app.auth.UserAuth;
import devisehx.model.DeviseModule.*;
import devisehx.model.DeviseResource;
import jobs.SendWelcomeEmailJob;
import models.ChatMessage;
import rails.active_record.Order;
import rails.active_record.Projection;

// User ActiveRecord model source of truth.
//
// Demonstrates: a typed Rails model with user-facing profile fields, a role
// enum column, `has_many` associations, validation metadata, and small
// app-owned helpers that still emit plain Ruby methods.
// Type safety: `User.f.name`, `User.f.email`, `User.f.role`, and `User.a.todos`
// are generated from this class; query helpers inherited from `Base<User>`
// preserve `User` relation types. `role` is a `Role`, not a String: see
// `models/Role.hx`.
// IntelliSense: editors should complete model fields, field refs, association
// refs, and inherited ActiveRecord-style query methods.
// Ruby/Rails output: a normal `ApplicationRecord` model with Rails association,
// validation and `enum` macros, plus Devise's ordinary `devise :...` class
// macro.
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

	// `@:railsEnum` on a field typed as an enum abstract takes its values from
	// the type: this emits `enum :role, {member: "member", ...}, validate: true`.
	// `validate: true` is the Rails option that turns an unknown role from a
	// form into a validation error, not an `ArgumentError`. The model needs no
	// separate String inclusion list for the role.
	// `defaultValue` is the database default; it is checked against `Role`.
	@:railsColumn({index: true, defaultValue: "member"})
	@:railsEnum({validate: true})
	public var role:Role;

	// Devise owns these transient runtime accessors rather than database columns.
	// The generic external-attribute contract adds them to typed create/update
	// carriers without emitting an accessor, schema field, or migration. Haxe
	// completion therefore includes both values while generated Ruby still calls
	// ordinary Devise-backed `password`/`password_confirmation` writers.
	@:railsExternalAttribute
	public var password:String;

	@:native("password_confirmation")
	@:railsExternalAttribute
	public var passwordConfirmation:String;

	// `dependent` is checked: "destory" is a compile error. `inverseOf` is
	// checked against the associations that `Todo` declares: "usr" is a
	// compile error that suggests "user".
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

	// The welcome mail for every new user, wherever the app creates one.
	// `after_create_commit` runs after the transaction commits, so a worker on
	// another connection can always load the user. `after_create` would run too
	// early, and a rollback would still send the mail.

	@:railsCallback("after_create_commit")
	function sendWelcomeEmail():Void {
		SendWelcomeEmailJob.performLater(this);
	}

	// The switch is exhaustive: add `var Owner = "owner";` to `Role` and this
	// method stops compiling until it has a label for the new role.
	public function roleLabel():String {
		return switch (role) {
			case Member: "Member";
			case Admin: "Admin";
			case Maintainer: "Maintainer";
			case Guest: "Guest";
		}
	}

	// Try it: change `Admin` below to `Role.Owner` and recompile. Haxe fails with
	// `Abstract<models.Role> has no field Owner`. In plain Rails,
	// `role == "owner"` is always false and nothing reports it.
	public function canManageUsers():Bool {
		return role == Admin;
	}

	// "Who has the most to do": one line for each user with open todos, the most
	// open todos first. One SQL query reads two tables.
	// Try it: delete `.joins(User.a.todos)` and recompile. Haxe stops with
	// "Todo is not joined: add `.joins(User.a.todos)` to the source". In plain
	// Rails the missing join is a `StatementInvalid` when the query runs.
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

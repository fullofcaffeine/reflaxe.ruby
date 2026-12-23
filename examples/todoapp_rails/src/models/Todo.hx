package models;

import models.Priority;
import models.User;

// Todo ActiveRecord model source of truth.
//
// Demonstrates: typed Rails columns, belongs-to association metadata,
// validation metadata, timestamps, and a model-owned Rails scope.
// Type safety: `@:railsColumn` drives generated field refs (`Todo.f.title`,
// `Todo.f.userId`), `@:belongsTo` drives association refs (`Todo.a.user`), and
// `Base<Todo>` makes query chains return typed `Relation<Todo>`.
// IntelliSense: editors should complete fields, `Todo.f.*`, `Todo.a.user`,
// `Todo.where`, `Todo.incomplete`, and relation methods.
// Ruby/Rails output: a normal `ApplicationRecord` model with Rails macros;
// typed schema facts stay in Haxe metadata unless a Rails artifact needs them.
//
// Try it: rename `title` to `name` below and recompile. Haxe stops at every
// stale use before Rails runs:
// 1. first in this file: "@:validates target title must match a
//    @:railsColumn field" for `titleValidation`;
// 2. after you fix this file, one error per stale use in the same run:
//    `Todo.f.title` in `TodosController` and `TodoFormView` ("has no field
//    title"), `${todo.title}` in `TodoListView` and `TodoSummaryView`
//    ("models.Todo has no field title"), and the typed test params;
// The old migrations stay valid: `CreateTodos` made `title`, so `UpdateTodos` can
// still change it. The database needs a new migration with
// `RenameColumn("todos", "title", "name")`. Haxe does not report it when that
// migration is missing.
// In plain Rails each stale use is a `NoMethodError` at request time or a
// silently dropped param.
//
// Try it: change `inverseOf: "todos"` on `user` below to `inverseOf: "todoz"`.
// Haxe stops with "@:belongsTo option inverseOf on Todo.user names "todoz",
// but User has no association with that name. Did you mean "todos"?". The
// compiler checks the name against the associations that `User` declares. In
// plain Rails the typo raises `InverseOfAssociationNotFoundError` when the
// association is first used.
@:railsModel("todos")
@:railsTimestamps
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true})
	public var title:String;

	@:railsColumn({dbType: "text", defaultValue: ""})
	public var notes:String;

	@:railsColumn({defaultValue: false})
	public var isCompleted:Bool;

	// Added by `migrations.UpdateTodos` as `integer NOT NULL DEFAULT 0` with a
	// `priority >= 0` check constraint. `values` maps each `Priority` name to
	// the stored number, so `ORDER BY priority DESC` puts urgent work first.
	// `defaultValue` is the stored number of `Normal`.
	// `validate: true` makes an unknown name from a form a model error, not an
	// `ArgumentError`.
	@:railsColumn({index: true, defaultValue: 0})
	@:railsEnum({values: {normal: 0, high: 1, urgent: 2}, validate: true})
	public var priority:Priority;

	@:railsColumn({index: true})
	public var userId:Int;

	@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "todos"})
	public var user:rails.ActiveRecord.BelongsTo<User>;

	@:validates({presence: true})
	public var titleValidation:rails.ActiveRecord.Validation<String>;

	@:validates({length: {maximum: 500}, allowBlank: true})
	public var notesValidation:rails.ActiveRecord.Validation<String>;

	@:validates({numericality: {onlyInteger: true, greaterThan: 0}})
	public var userIdValidation:rails.ActiveRecord.Validation<Int>;

	@:beforeValidation
	public function normalizeTitle():Void {
		if (title != null) {
			title = StringTools.trim(title);
		}
		if (notes != null) {
			notes = StringTools.trim(notes);
		}
	}

	// The switch is exhaustive, as in `User.roleLabel`: a new `Priority` value
	// does not compile until it has a label.
	public function priorityLabel():String {
		return switch (priority) {
			case Normal: "Normal";
			case High: "High";
			case Urgent: "Urgent";
		}
	}

	// `@:railsScope` emits `scope :incomplete, -> { where(is_completed: false) }`,
	// the shape Rails developers expect in `app/models`. Callers still get a
	// typed `Relation<Todo>` and can keep chaining typed criteria.

	@:railsScope
	public static function incomplete() {
		return Todo.where({isCompleted: false});
	}

	// The board's "open work" query, owned by the model so the page render and
	// the Turbo Stream refresh cannot drift. Highest priority first, then title.
	// The `(user_id, priority)` index from `migrations.UpdateTodos` serves it.
	public static function openFor(userId:Int) {
		return Todo.incomplete()
			.where({userId: userId})
			.order(Todo.f.priority.desc())
			.order(Todo.f.title.asc())
			.limit(10);
	}
}

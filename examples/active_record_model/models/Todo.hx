package models;

import models.User;

// Full typed ActiveRecord model fixture.
//
// Demonstrates: table naming, timestamps, typed columns, defaults, enum
// metadata (the literal form and the enum abstract form), nullable fields, indexes, uniqueness, associations, scopes, and
// lifecycle callbacks, and Rails-native typed scope declarations.
// Type safety: `Base<Todo>` makes static query APIs return `Relation<Todo>`;
// `@:railsColumn` generates field refs such as `Todo.f.title`; `@:belongsTo`
// generates association refs such as `Todo.a.user`; callbacks reference typed
// instance methods.
// IntelliSense: editors should complete model fields, generated refs/scopes,
// relation methods, and association helpers directly from this class.
// Ruby output: a normal Rails model with `self.table_name`, association macros,
// validations, enum declarations, and callbacks; typed schema facts stay in
// compile-time metadata unless a Rails artifact needs them.
@:railsModel("todos")
@:railsTimestamps
class Todo extends rails.active_record.Base<Todo> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true})
	public var title:String;

	@:railsColumn({defaultValue: false})
	public var completed:Bool;

	@:railsColumn({defaultValue: "open"})
	@:railsEnum({open: "open", done: "done"})
	public var status:String;

	@:railsColumn({nullable: true, dbType: "text"})
	public var notes:Null<String>;

	// Enum abstract columns: the Rails enum names come from the Haxe type, so
	// the two cannot drift, and `switch (todo.priority)` is exhaustive.
	// `values` maps each name to the integer that the column stores. Every
	// `TodoPriority` value needs an entry; a missing one is a compile error.
	// `defaultValue` is the database default, so it is a stored value.
	@:railsColumn({defaultValue: 1})
	@:railsEnum({values: {low: 0, normal: 1, high: 2}})
	public var priority:TodoPriority;

	// No `values`: each name is stored as itself in a string column.
	// `validate: true` on a nullable field emits `validate: {allow_nil: true}`.
	@:railsColumn({nullable: true})
	@:railsEnum({validate: true})
	public var review:Null<ReviewState>;

	@:railsColumn({unique: true})
	public var externalId:String;

	@:railsColumn({index: true})
	public var userId:Int;

	@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "todos"})
	public var user:rails.ActiveRecord.BelongsTo<User>;

	// Static variables: class-level settings that are not columns. Haxe code
	// reads and writes `Todo.pageSize` with its type checked; Ruby code reads
	// `Todo.page_size`. The model gets one `class << self` accessor block.
	// `pageSize` calls a method of the model, so Ruby assigns both values
	// below the methods, in declaration order.
	// The generated ref tables (`Todo.f`, `Todo.a`) are compile-time only and
	// are not in the Ruby model.
	// A static cannot take the name of an ActiveRecord class method (`limit`,
	// `count`, `where`): the accessor would replace it, so that is a compile
	// error that names the method.
	public static var pageSize:Int = defaultPageSize();
	public static var archiveAfterDays:Int = 30;

	static function defaultPageSize():Int {
		return 25;
	}

	@:railsScope
	public static function incomplete() {
		return Todo.where({completed: false});
	}

	@:railsScope
	public static function withStatus(status:String) {
		return Todo.where({status: status});
	}

	// A typed scope over an enum column: callers pass a `TodoPriority`, never
	// a String or an Int.

	@:railsScope
	public static function withPriority(priority:TodoPriority) {
		return Todo.where({priority: priority});
	}

	// Exhaustive: a new `TodoPriority` value stops this method compiling until
	// it has a weight.
	public function priorityWeight():Int {
		return switch (priority) {
			case Low: 1;
			case Normal: 2;
			case High: 3;
		}
	}

	@:railsDefaultScope
	public static function orderedByTitle() {
		return Todo.order(Todo.f.title.asc());
	}

	@:beforeValidation
	public function normalizeTitle():Void {}

	@:validates({presence: true, length: {minimum: 3}})
	public var titleValidation:rails.ActiveRecord.Validation<String>;

	@:validates({length: {maximum: 500}, allowNil: true})
	public var notesValidation:rails.ActiveRecord.Validation<Null<String>>;

	@:validates({presence: true, uniqueness: true, format: {with: ~/^[a-z0-9-]+$/}})
	public var externalIdValidation:rails.ActiveRecord.Validation<String>;

	@:validates({inclusion: {within: ["open", "done"]}})
	public var statusValidation:rails.ActiveRecord.Validation<String>;

	@:validates({numericality: {onlyInteger: true, greaterThan: 0}})
	public var userIdValidation:rails.ActiveRecord.Validation<Int>;

	@:railsCallback("after_commit")
	public function publishLifecycleEvent():Void {}
}

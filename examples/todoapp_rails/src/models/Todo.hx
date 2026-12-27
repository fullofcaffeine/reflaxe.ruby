package models;

import rails.active_record.ModelErrors.errors;
import shared.TodoRules;

// Try it: rename `title` to `name` here. Haxe reports each use that is now
// wrong, in this file with "Unknown identifier : title", then in the
// controller, the views and the tests. In Rails each one is a `NoMethodError`
// or a dropped param, one request at a time.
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

	// Stored as a number, so the database can sort by urgency.
	@:railsColumn({index: true, defaultValue: 0})
	@:railsEnum({values: {normal: 0, high: 1, urgent: 2}, validate: true})
	public var priority:Priority;

	@:railsColumn({index: true})
	public var userId:Int;

	// Each open board of the user shows a change at once, without code in a controller.
	//
	// Try it: add `@:broadcastsRefreshes` to `title`. Haxe stops with
	// "@:broadcastsRefreshes belongs on the model, on a @:belongsTo or @:hasOne
	// field, or on a method that returns a StreamName".
	@:belongsTo({optional: false, foreignKey: "userId", inverseOf: "todos"})
	@:broadcastsRefreshes
	public var user:rails.ActiveRecord.BelongsTo<User>;

	@:validates({length: {maximum: 500}, allowBlank: true})
	public var notesValidation:rails.ActiveRecord.Validation<String>;

	@:beforeValidation
	public function trimText():Void {
		if (title != null) {
			title = StringTools.trim(title);
		}
		if (notes != null) {
			notes = StringTools.trim(notes);
		}
	}

	@:validate
	function checkTitle():Void {
		var problem = TodoRules.titleProblem(title);
		if (problem != null) {
			errors(this).add(Todo.f.title, problem);
		}
	}

	public function priorityLabel():String {
		return switch (priority) {
			case Normal: "Normal";
			case High: "High";
			case Urgent: "Urgent";
		}
	}

	@:railsScope
	public static function incomplete() {
		return Todo.where({isCompleted: false});
	}

	// The list on the board: the most urgent work first.
	public static function openFor(userId:Int) {
		return Todo.incomplete()
			.where({userId: userId})
			.order(Todo.f.priority.desc())
			.order(Todo.f.title.asc())
			.limit(10);
	}
}

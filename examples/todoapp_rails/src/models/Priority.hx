package models;

// Try it: add `var Low = "low";`. Haxe stops with "@:railsEnum values has no
// entry for low" at `Todo.priority`. After you add a number there, it stops at
// the `switch` in `Todo.priorityLabel`.
enum abstract Priority(String) {
	var Normal = "normal";
	var High = "high";
	var Urgent = "urgent";

	public inline function toString():String {
		return this;
	}
}

package models;

// The closed set of todo priorities, stored as an integer.
//
// Demonstrates: a Rails enum over an integer column. The values here are the
// Rails enum names; `Todo.priority` maps each name to the stored number, so
// the database still sorts by urgency.
// Type safety: `Priority.Critical` does not exist, so it is a compile error in
// a query, a form option, or a test. A plain String or Int is not a `Priority`.
// Try it: add `var Low = "low";` below and recompile. Haxe fails with
// "@:railsEnum values has no entry for low" at `Todo.priority`. After you add
// a number there, it stops at the `switch` in `Todo.priorityLabel`.
// IntelliSense: editors should complete the three values after `Priority.`.
// Ruby/Rails output: no Ruby type. Each value is the Rails enum name.
enum abstract Priority(String) {
	var Normal = "normal";
	var High = "high";
	var Urgent = "urgent";

	// The explicit way out to text, for an HTML `value` attribute. See
	// `Role.toString` for why this is not an implicit conversion.
	public inline function toString():String {
		return this;
	}
}

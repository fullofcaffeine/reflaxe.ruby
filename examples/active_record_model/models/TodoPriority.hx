package models;

// Enum abstract for an integer enum column.
//
// Demonstrates: the Haxe values are the Rails enum names, and
// `@:railsEnum({values: {low: 0, ...}})` on `Todo.priority` maps each name to
// the integer that the column stores.
// Type safety: the abstract is backed by String because Rails reads an enum
// attribute as its name, even for an integer column. An Int-backed abstract
// is a compile error on a `@:railsEnum` field.
// Ruby output: none. `High` is the String "high" wherever it is used.
enum abstract TodoPriority(String) {
	var Low = "low";
	var Normal = "normal";
	var High = "high";
}

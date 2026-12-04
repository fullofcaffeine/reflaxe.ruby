package rules;

// A plain class in another package, used by a static initializer of
// `admin.TodoDefaults`.
//
// Demonstrates: the generated `admin/todo_defaults.rb` requires this file with
// a path relative to its own output file (`../rules/title_rules`).
class TitleRules {
	public static function fallback():String {
		return Words.capitalize("untitled");
	}
}

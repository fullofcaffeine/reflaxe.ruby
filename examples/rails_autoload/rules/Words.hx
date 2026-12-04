package rules;

// Reached only through the body of `TitleRules.fallback`.
//
// Demonstrates: a static initializer needs every class that its code can run,
// not only the classes it names. `admin/todo_defaults.rb` requires this file
// too, because nothing else loads it before the initializer runs.
class Words {
	public static function capitalize(word:String):String {
		return word.charAt(0).toUpperCase() + word.substr(1);
	}
}

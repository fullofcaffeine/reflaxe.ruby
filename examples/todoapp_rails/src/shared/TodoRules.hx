package shared;

// The rule for the title of a todo. The model checks it before each save, and
// the browser checks it before it sends the form. Rails needs one rule in Ruby
// and a second one in JavaScript.
class TodoRules {
	public static inline var titleMaximum = 120;

	/** The message for a bad title, or null. **/
	public static function titleProblem(title:Null<String>):Null<String> {
		if (title == null || StringTools.trim(title) == "") {
			return "can't be blank";
		}
		// A `UnicodeString` counts an emoji as one character, in Ruby and in JavaScript.
		return (title : UnicodeString).length > titleMaximum ? 'is too long (maximum is $titleMaximum characters)' : null;
	}
}

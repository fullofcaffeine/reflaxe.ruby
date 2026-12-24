package rules;

// A class that nothing refers to.
class PageRule {
	public static function label(count:Int):String {
		return count == 1 ? "1 page" : count + " pages";
	}
}

import rails.action_view.H;

/** Each statement gives one text helper an argument of the wrong type. **/
class Main {
	static function main() {
		H.excerpt("This is an example", 42, 5, "...");
		H.highlight("You searched for: rails", 42, null, true);
		H.wordWrap(42, 8, "\n");
		H.sanitizeCss(42);
		H.stripTags(42);
		H.stripLinks(42);
		H.escapeOnce(42);
		H.cdataSection(42);
		H.currentCycle(42);
		H.resetCycle(42);
	}
}

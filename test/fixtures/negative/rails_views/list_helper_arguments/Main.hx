import rails.action_view.H;

/** Each statement gives one helper a list with an item of the wrong type. **/
class Main {
	static function main() {
		H.sanitize("<b>Bold</b>", ["b", 42], null);
		H.toSentence(["Draft", 42], null, null, null);
		H.safeJoin(["Draft", 42], " / ");
		H.tokenList(["btn", 42]);
		H.classNames(["btn", 42]);
		H.cycle(["odd", 42], null);
	}
}

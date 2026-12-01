package unitstd_ruby;

/**
	Focused Ruby EReg checks for behavior not exhaustively named by upstream.

	The upstream fixture owns the broad Haxe contract. These assertions keep the
	Ruby bridge honest for matchSub offsets, case-insensitive flags, dot-all
	lowering, and callback-visible match state.
**/
class ERegSemantics {
	public static function run():Void {
		var caseInsensitive = ~/ruby/i;
		Assert.isTrue(caseInsensitive.match("RuBy"), "EReg i option should lower to Ruby ignorecase");

		var dotAll = new EReg("a.b", "s");
		Assert.isTrue(dotAll.match("a\nb"), "EReg s option should lower to Ruby dot-all mode");

		var sub = ~/b./;
		Assert.isTrue(sub.matchSub("abcbd", 2, 3), "EReg.matchSub should search inside the requested substring");
		var pos = sub.matchedPos();
		Assert.isTrue(pos.pos == 3, "EReg.matchSub matchedPos should be relative to the original string");
		Assert.isTrue(sub.matchedLeft() == "abc", "EReg.matchSub matchedLeft should preserve original prefix");
		Assert.isTrue(sub.matchedRight() == "", "EReg.matchSub matchedRight should preserve original suffix");

		var seen = "";
		var mapped = ~/(b)(c)/.map("abc", function(e) {
			seen = e.matched(1) + e.matched(2) + ":" + e.matchedLeft() + ":" + e.matchedRight();
			return "BC";
		});
		Assert.isTrue(mapped == "aBC", "EReg.map should replace through callback output");
		Assert.isTrue(seen == "bc:a:", "EReg.map callback should observe current match state");

		// Empty matches in `split`. Haxe targets disagree here, so the Ruby rule
		// is asserted in this Ruby-only lane and not against the interpreter
		// (see the `split` documentation in `std/ruby/_std/EReg.hx`).
		Assert.sameArray(["", "a", "b"], ~//g.split("ab"), "EReg.split keeps the character it steps over after an empty match");
		Assert.sameArray(["", "ab"], ~//.split("ab"), "EReg.split without g splits once at an empty match");
		Assert.sameArray(["ba", "na", "na"], ~/(?=n)/g.split("banana"), "EReg.split adds one boundary for each empty match");
		Assert.sameArray([""], ~//g.split(""), "EReg.split of an empty string returns one empty field");
		Assert.sameArray(["", "é", "я"], ~//g.split("éя"), "EReg.split steps over one whole non-ASCII character");

		// `map` never searches at the end of the string, like Haxe's generic
		// implementation: no callback for the empty match after the last character.
		var calls = 0;
		var spaced = ~//g.map("éя", function(e) {
			calls++;
			return "-";
		});
		Assert.isTrue(spaced == "-é-я", "EReg.map steps over one whole non-ASCII character after an empty match");
		Assert.isTrue(calls == 2, "EReg.map does not match at the end of the string");

		var positions:Array<Int> = [];
		~/я/g.map("éяéя", function(e) {
			positions.push(e.matchedPos().pos);
			return e.matchedLeft().length + ":" + e.matchedRight().length;
		});
		Assert.sameArray([1, 3], positions, "EReg.map reports character positions for non-ASCII text");
	}
}

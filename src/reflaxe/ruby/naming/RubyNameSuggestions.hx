package reflaxe.ruby.naming;

/**
	"Did you mean" hints for compile-time diagnostics about a mistyped name.

	Macros and compiler passes that reject an unknown option, column, or
	association name use this to point at the closest declared name, so a typo
	is fixed from the message alone. The module is pure string logic: it has no
	compiler state and is safe at macro time.
**/
class RubyNameSuggestions {
	/**
		The candidate closest to `name`, or `null` when none is close enough to
		be a likely typo. The allowed distance grows with the name length (one
		edit for short names, up to three), so unrelated names are not offered.
	**/
	public static function closest(name:String, candidates:Array<String>):Null<String> {
		var limit = name.length <= 4 ? 1 : (name.length <= 8 ? 2 : 3);
		var best:Null<String> = null;
		var bestDistance = limit + 1;
		for (candidate in candidates) {
			var distance = editDistance(name.toLowerCase(), candidate.toLowerCase());
			if (distance < bestDistance) {
				best = candidate;
				bestDistance = distance;
			}
		}
		return best;
	}

	/** ` Did you mean "x"?` for the closest candidate, or an empty string. **/
	public static function hint(name:String, candidates:Array<String>):String {
		var match = closest(name, candidates);
		return match == null ? "" : ' Did you mean "' + match + '"?';
	}

	/** Levenshtein distance with two rolling rows. **/
	static function editDistance(a:String, b:String):Int {
		var previous = [for (i in 0...b.length + 1) i];
		for (i in 0...a.length) {
			var current = [i + 1];
			for (j in 0...b.length) {
				var substitution = previous[j] + (a.charCodeAt(i) == b.charCodeAt(j) ? 0 : 1);
				var insertion = current[j] + 1;
				var deletion = previous[j + 1] + 1;
				var cost = substitution < insertion ? substitution : insertion;
				current.push(cost < deletion ? cost : deletion);
			}
			previous = current;
		}
		return previous[b.length];
	}
}

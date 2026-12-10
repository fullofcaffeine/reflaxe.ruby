package negative;

import Main.RubyInterop;

// Negative fixture: this file must not compile.
//
// Mistake: a misspelled Ruby keyword argument (`nme:` for `name:`).
// In plain Ruby: the call raises `ArgumentError (missing keyword: :name)` when
// it runs. Here the extern's keyword type rejects the object literal.
// Checked by `npm run test:ruby-interop`, which compiles this file and requires
// the error below at this file.
// Expected compile error: Object requires field name
class KeywordTypo {
	static function main() {
		Sys.println(RubyInterop.describe({nme: "interop", count: 3}));
	}
}

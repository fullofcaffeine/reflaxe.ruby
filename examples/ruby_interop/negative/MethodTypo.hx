package negative;

import Main.ShellWords;

// Negative fixture: this file must not compile.
//
// Mistake: a misspelled method of a Ruby library (`splitt` for `split`).
// In plain Ruby: `NoMethodError (undefined method 'splitt' for module
// Shellwords)` when the line runs. Here the extern names the methods that
// exist, and the compiler suggests the right one.
// Checked by `npm run test:ruby-interop`, which compiles this file and requires
// the error below at this file.
// Expected compile error: Class<ShellWords> has no field splitt (Suggestion: split)
class MethodTypo {
	static function main() {
		Sys.println(ShellWords.splitt("deploy --tag 'release candidate'"));
	}
}

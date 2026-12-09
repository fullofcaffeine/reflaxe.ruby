package admin;

import rules.TitleRules;

// Static initializers in Rails mode.
//
// Demonstrates: class-level state that Ruby assigns while the class file
// loads. Rails mode has no loader that orders files, so the generated file
// must require what its initializers need:
// - `title` calls `TitleRules.fallback()`, which calls `rules.Words` in its
//   body. The file requires both, by their real output paths.
// - `limit` calls `Limits.twice`, a static inline function. The call is
//   inlined and `admin.Limits` is not emitted, so no require names it.
// - `summary` calls `describe()` of this class, so the compiler writes the
//   assignments below the methods.
// Type safety/IntelliSense: all three are ordinary typed static fields.
// Ruby output: `require_relative` lines for emitted files only, and class-level
// `@title = ...` assignments after `def self.describe`.
class TodoDefaults {
	public static var title:String = TitleRules.fallback();
	public static var limit:Int = Limits.twice(4);
	public static var summary:String = describe();

	static function describe():String {
		return title + ":" + limit;
	}
}

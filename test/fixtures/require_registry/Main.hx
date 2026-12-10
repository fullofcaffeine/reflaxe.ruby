// Compiler fixture for `scripts/ci/require-registry-smoke.js`: `require` lines
// from metadata. It was `examples/require_metadata`; it pins compiler output and
// is not teaching material.
//
// Pinned: `@:rubyRequire` and `@:rubyRequireRelative` lines are collected from
// every extern, de-duplicated (`json` is declared twice), sorted, and written
// before the generated files load. The declaration order below is the reverse
// of the emitted order, so a registry that kept declaration order fails.
//
// The program runs. The committed Ruby side (`support/*.rb`) uses `JSON` and
// `Date` without requiring them, so the run fails unless the generated
// `require "json"` and `require "date"` lines load first. The smoke copies
// `support/` next to the output and compares stdout with `expected.stdout`.
// Type safety: the externs give Haxe typed signatures (`count` returns `Int`)
// for Ruby modules that only the support files define.

@:rubyRequire("set")
@:rubyRequire("json")
@:rubyRequire("json")
@:rubyRequireRelative("./support/json_keys")
@:native("JsonKeys")
extern class JsonKeys {
	/** The number of distinct top-level keys of a JSON object text. **/
	public static function count(text:String):Int;
}

@:rubyRequire("date")
@:rubyRequireRelative("./support/calendar")
@:native("Calendar")
extern class Calendar {
	/** The ISO 8601 text of a calendar date. **/
	@:native("iso_date")
	public static function isoDate(year:Int, month:Int, day:Int):String;
}

class Main {
	static function main() {
		Sys.println(JsonKeys.count('{"name":"ruby","count":2}'));
		Sys.println(Calendar.isoDate(2026, 12, 3));
	}
}

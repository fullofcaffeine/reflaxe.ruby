// Runtime fixture for `scripts/ci/ruby-interop-smoke.js`.
//
// Proves that the implicit String <-> `ruby.Symbol` conversions cross the Ruby
// boundary as the type the extern declares: a String passed where a Symbol is
// expected reaches Ruby as a real Symbol (a literal or `to_sym`), and a Symbol
// used as a String reaches Ruby as a String (`to_s`). The smoke copies the Ruby
// side (`support/symbol_probe.rb`) next to the output; each probe method
// reports the Ruby class it received, so a String sent as a Symbol prints
// `String:...` and fails.
import ruby.Symbol;

@:rubyRequireRelative("./support/symbol_probe")
@:native("SymbolProbe")
extern class SymbolProbe {
	public static function kind(value:Symbol):String;

	@:rubyKwargs
	public static function tags(options:{tags:Array<Symbol>}):String;

	@:native("string_kind")
	public static function stringKind(value:String):String;
}

class Main {
	static function computedName():String {
		return "computed";
	}

	static function main() {
		// String literals: a Symbol literal, quoted when the text is not a plain identifier.
		Sys.println(SymbolProbe.kind("ready"));
		Sys.println(SymbolProbe.kind("needs quoting"));

		// Non-constant Strings: `to_sym` at the conversion site.
		var dynamicName = computedName();
		Sys.println(SymbolProbe.kind(dynamicName));
		Sys.println(SymbolProbe.kind(computedName() + "_suffix"));

		// A typed local holds the Symbol, so later uses need no conversion.
		var stored:Symbol = "stored";
		Sys.println(SymbolProbe.kind(stored));

		// Array elements convert one by one, mixed with explicit `Symbol.of`.
		Sys.println(SymbolProbe.tags({tags: ["fast", Symbol.of("typed"), dynamicName]}));

		// `Symbol.of` as a function value runs the std body, not the call-site lowering.
		var toSymbol = Symbol.of;
		Sys.println(SymbolProbe.kind(toSymbol("by_reference")));

		// Symbol -> String: implicit and explicit conversions both emit `to_s`.
		Sys.println(SymbolProbe.stringKind(stored));
		Sys.println(SymbolProbe.stringKind(stored.toString()));
		Sys.println(stored == "stored");
		Sys.println(stored == Symbol.of("stored"));
	}
}

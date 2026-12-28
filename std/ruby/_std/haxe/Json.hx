package haxe;

@:rubyRequire("json")
/**
	Haxe JSON semantics over Ruby's native parser and generator.

	The runtime adapter is limited to behavior where Ruby JSON differs from the
	Haxe contract; valid parsing and final encoding remain native Ruby operations.
**/
class Json {
	public static function parse(text:String):Dynamic {
		// JSON values are deliberately open at this std API boundary. Ruby parser
		// failures cross Haxe try/catch through the compiler's StandardError rescue.
		// Haxe rejects comments and unknown string escapes such as `\x`. json 2.20
		// and later reject both under `allow_comments: false`; older json versions
		// ignore that option, so the runtime check raises the parser error for them.
		untyped __ruby__("HXRuby.json_reject_lax_syntax({0})", text);
		// Replace either unpaired surrogate with U+FFFD so the parser can
		// produce a valid UTF-8 string on both json 2 and json 3.
		text = untyped __ruby__("HXRuby.json_replace_lone_surrogates({0})", text);
		// Haxe keeps the last value of a duplicated object key. The json gem raises
		// for it from json 3.0 (and warns from 2.13), unless the caller opts in;
		// older json versions ignore the option and already keep the last value.
		return untyped __ruby__("JSON.parse({0}, allow_duplicate_key: true, allow_comments: false)", text);
	}

	public static function stringify(value:Dynamic, ?replacer:Dynamic, ?space:String):String {
		// Some native-target callers historically pass pretty-print spacing as the
		// second argument. Keep that compatibility at this explicit Dynamic std seam.
		if (space == null && replacer != null && untyped __ruby__("{0}.is_a?(String)", replacer)) {
			space = untyped replacer;
			replacer = null;
		}
		// Ruby JSON owns encoding, while this adapter supplies the Haxe-only
		// replacer, non-finite-number, enum, and generated-class semantics.
		var prepared:Dynamic = untyped __ruby__("HXRuby.json_prepare({0}, {1})", value, replacer);
		if (space != null) {
			return untyped __ruby__("JSON.pretty_generate({0}, indent: {1})", prepared, space);
		}
		return untyped __ruby__("JSON.generate({0})", prepared);
	}
}

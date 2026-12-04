package ruby;

/**
	A Ruby `Symbol` (`:ready`), typed separately from `String` so externs can say
	which of the two Ruby expects.

	The abstract wraps `String` only so Haxe has a compile-time carrier; at
	runtime the value is a real Ruby Symbol. Both conversions are therefore
	functions, not the no-op `from String to String` header casts: a header cast
	emits nothing, which sent a Ruby String to APIs typed as `Symbol` (and a Ruby
	Symbol to APIs typed as `String`).

	The compiler lowers every call to these two functions directly, so the bodies
	below only run when a function is used as a value (for example
	`names.map(Symbol.of)`):

	- `Symbol.of("ready")` or an implicit `"ready"` emits `:ready`
	  (`:"needs quoting"` when the text is not a plain identifier);
	- a non-constant String emits `value.to_sym`;
	- a Symbol used as a String emits `symbol.to_s`.
**/
abstract Symbol(String) {
	/**
		Converts a String to a Ruby Symbol.

		`@:from` makes Haxe insert this call wherever a String is passed where a
		Symbol is expected, so the implicit conversion and the explicit call share
		one lowering. A `null` String is not a valid Symbol name: Ruby raises
		`NoMethodError` on `nil.to_sym`.
	**/
	@:from
	public static function of(value:String):Symbol {
		// Native seam: Haxe has no typed view of `String#to_sym`; the result is a Ruby Symbol.
		return untyped __ruby__("{0}.to_sym", value);
	}

	/**
		Converts the Symbol to its String name.

		`@:to` makes Haxe insert this call wherever a Symbol is used as a String,
		so the receiver gets a real Ruby String (`:ready.to_s`).
	**/
	@:to
	public function toString():String {
		// Native seam: `this` is a Ruby Symbol at runtime, so the String has to come from `Symbol#to_s`.
		return untyped __ruby__("{0}.to_s", this);
	}
}

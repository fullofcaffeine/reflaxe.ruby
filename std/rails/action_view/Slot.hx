package rails.action_view;

/**
	Typed RailsHx component slot: a partial local that holds markup.

	Rails does not have Phoenix-style HEEx slots. RailsHx models reusable
	component content as a captured ActionView buffer passed through a typed
	partial local, so missing slot locals are caught by Haxe before Rails renders.
	At runtime a slot is the `ActiveSupport::SafeBuffer` that `capture do ... end`
	returns, which ERB prints without escaping it again.

	The abstract is opaque. A slot value comes from one of two places:

	- `Slot.content()`, the marker for the matching slot local of a
	  `<component>` call. The compiler replaces it with the captured children;
	- `Slot.text(value)`, plain text for a partial rendered with `<partial>`.
	  The value is an ordinary Ruby string, so ERB escapes it.

	Earlier releases declared `abstract Slot(Dynamic) from Dynamic to Dynamic`,
	so a `String` or any other value type-checked as a slot. In a `<component>`
	call the compiler then discarded the value and passed the captured children
	instead; in a `<partial>` the value was printed as text. `Slot.text(...)`
	keeps the second use, explicitly. To keep code from earlier releases
	compiling in major 1, a `String` still converts implicitly, with a
	deprecation warning; `-D reflaxe_ruby_strict_slots` removes the conversion.
	Other values, which only the old `from Dynamic` accepted, are rejected.
	In a `<component>` call the compiler passes the captured children in the
	slot local and drops any other value written there, so a value other than
	`Slot.content()` is a compile-time warning, and an error under the same
	define (`reflaxe.ruby.rails.RailsComponentSlotPolicy`).
**/
abstract Slot(String) {
	inline function new(value:String) {
		this = value;
	}

	/**
		Marks the slot local of a `<component>` call. The compiler passes the
		captured child markup in its place; anywhere else it is a compile error.
	**/
	public static function content():Slot {
		return null;
	}

	/**
		Plain text in a slot local of a `<partial>` render. ERB escapes it, so
		markup in `value` is shown as text, not rendered.
	**/
	public static inline function text(value:String):Slot {
		return new Slot(value);
	}

	#if !reflaxe_ruby_strict_slots
	@:from
	@:deprecated("A String is not a Slot. In a <partial> slot local write Slot.text(value), which ERB escapes the same way; in a <component> call the compiler ignores this value and passes the captured children, so write Slot.content(). -D reflaxe_ruby_strict_slots makes this an error.")
	static inline function implicitText(value:String):Slot {
		return new Slot(value);
	}
	#end
}

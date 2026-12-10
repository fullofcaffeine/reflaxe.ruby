package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/**
	Checks the value of the slot local in a `<component>` call.

	A `<component>` captures its children into an ActionView buffer and passes
	the buffer as the slot local of the partial. The compiler therefore never
	emits the value written for that local: it emits the captured buffer.
	`Slot.content()` is the marker that says so. Earlier releases accepted any
	value there (a deprecated `String`, `Slot.text(...)`, a slot forwarded from
	the enclosing partial) and dropped it without a word, so the page showed
	the children where the author expected the value.

	The generated ERB does not change. A value other than `Slot.content()` is a
	warning; `-D reflaxe_ruby_strict_slots`, which already rejects a `String`
	as a `Slot`, makes it an error.
**/
class RailsComponentSlotPolicy {
	/** The define that also makes a `String` slot value a compile error; see `rails.action_view.Slot`. **/
	public static inline final STRICT_SLOTS_DEFINE = "reflaxe_ruby_strict_slots";

	/** Reports `value` unless it is `Slot.content()`. `slotName` is the Haxe name of the slot local. **/
	public static function checkComponentSlotValue(value:TypedExpr, slotName:String):Void {
		if (isSlotContent(value)) {
			return;
		}
		var message = "The <component> slot local \""
			+ slotName
			+ "\" is not Slot.content(). The compiler passes the captured children"
			+ " in this local and ignores the value written here, so the value never reaches the partial. Write "
			+ slotName
			+ ": Slot.content(),"
			+ " or render the partial with <partial> to pass this value.";
		if (Context.defined(STRICT_SLOTS_DEFINE)) {
			Context.error(message, value.pos);
		} else {
			Context.warning(message + " Define " + STRICT_SLOTS_DEFINE + " to make this an error.", value.pos);
		}
	}

	/** True for a `Slot.content()` call, through the casts and parentheses of the typer. **/
	static function isSlotContent(expr:TypedExpr):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FStatic(_.get() => owner, _.get().name => "content"))}, []):
				isSlotOwner(owner.pack.concat([owner.name]).join("."));
			case _:
				false;
		}
	}

	/** `Slot` is an abstract, so its static functions live on `_Slot.Slot_Impl_`. **/
	static function isSlotOwner(path:String):Bool {
		return path == "rails.action_view.Slot" || path == "rails.action_view._Slot.Slot_Impl_";
	}
}
#end

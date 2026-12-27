import views.ComponentCardView;
import views.ComponentShellView;

// Rails example: a partial used as a component with a slot.
//
// Demonstrates: `views/ComponentShellView.hx` renders
// `views/ComponentCardView.hx` through `<component>`. The child markup is
// captured and passed as the `body` local.
// Mistake prevented: a component call that omits or misspells a local.
// In plain Rails (general knowledge): `render partial:` with a missing local
// raises when the partial renders.
// Try it: in `ComponentShellView`, delete the `title:` line
// -> Object requires field title
// Try it: in `ComponentShellView`, replace `Slot.content()` with `"text"`
// -> Warning : (WDeprecated) A String is not a Slot (an error with
//    -D reflaxe_ruby_strict_slots)
// Negative fixtures: `scripts/ci/component-smoke.js` (`invalidSlot`,
// `invalidLocals`, `invalidTemplate`, `invalidExisting`, `invalidSlotName`,
// `stringSlot`).
// Mistake prevented too: a card style that does not exist. `tone` is a
// `CardTone`, so `tone: Warn` or `tone: "warn"` does not compile. In Rails, the
// card renders without its style.
// Limit: `Component.of` takes the slot name as a String constant, so the plain
// literal `"body"` compiles in place of `CardSlots.body`. A wrong slot name
// still fails, because `Slot.content()` must match the named local.
// Rails output: `app/views/components/_card.html.erb` and `show.html.erb`.
class Main {
	public static function main():Void {
		// The imports compile both views into ERB. A template class has no
		// Ruby constant, so runtime code does not name it.
		Sys.println("components");
	}
}

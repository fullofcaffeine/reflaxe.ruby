import views.ComponentCardView;
import views.ComponentShellView;

// Rails example: a partial used as a component with a slot.
//
// Demonstrates: `views/ComponentShellView.hx` renders
// `views/ComponentCardView.hx` through `<component>`. The child markup is
// captured and passed as the `body` local.
// Mistake prevented: a component call that omits a local or passes the wrong
// type.
// In plain Rails (general knowledge): `render partial:` with a missing local
// raises when the partial renders.
// Try it: in `ComponentShellView`, delete the `title:` line
// -> Object requires field title
// Negative fixtures: `scripts/ci/component-smoke.js` (`invalidSlot`,
// `invalidLocals`, `invalidTemplate`, `invalidExisting`, `invalidSlotName`).
// Limit: `CardSlot` in `shared/CardSlots.hx` converts from any String, so the
// plain literal `"body"` compiles in place of `CardSlots.body`. A wrong slot
// name still fails, because `Slot.content()` must match the named local.
// Rails output: `app/views/components/_card.html.erb` and `show.html.erb`.
class Main {
	public static function main():Void {
		var card:Class<ComponentCardView> = ComponentCardView;
		var shell:Class<ComponentShellView> = ComponentShellView;
		Sys.println(card != null && shell != null);
	}
}

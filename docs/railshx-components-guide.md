# RailsHx Components Guide

RailsHx components are typed HHX partial composition over Rails ActionView. They
do not introduce a custom component runtime and they do not copy Phoenix slots.
Generated output is normal Rails ERB: `capture do ... end` plus
`render partial:`.

## Component Contract

Create a reusable component partial with typed locals. Slot content is modeled
as a typed `Slot` local:

```haxe
import rails.action_view.HtmlNode;
import rails.action_view.Slot;

typedef CardLocals = {
	var title:String;
	var body:Slot;
}

@:railsTemplate("components/_card")
@:railsTemplateAst("render")
class CardView {
	public static function render(locals:CardLocals):HtmlNode {
		return <article>
			<h2>${locals.title}</h2>
			${locals.body}
		</article>;
	}
}
```

Small presentation helpers can live next to the component partial. Use scalar
helpers for text or attribute values, and `HtmlNode` helpers for repeated child
markup:

```haxe
static function badge(text:String):HtmlNode {
	return <span class="badge">${text}</span>;
}

static function cardClass(tone:String):String {
	return "card card--" + tone;
}
```

Calls such as `${badge("New")}` lower to markup at the call site, while
`class=${cardClass(locals.tone)}` lowers to an escaped ERB expression. No Ruby
helper method or component runtime is emitted for these view-local helpers.

## Rendering

Prefer `Component.of(...)` for RailsHx-owned components:

```haxe
import rails.action_view.Component as RailsComponent;
import rails.action_view.HtmlNode;
import rails.action_view.Slot;

class CardSlots {
	public static inline var body:String = "body";
}

@:railsTemplate("components/show")
@:railsTemplateAst("render")
class CardShellView {
	public static function render():HtmlNode {
		return <component component=${RailsComponent.of(CardView, CardSlots.body)} locals=${{
			title: "Typed component",
			body: Slot.content()
		}}>
			<p>Captured HHX children.</p>
		</component>;
	}
}
```

This lowers to Rails-native ERB:

```erb
<% railshx_component_body = capture do %>
  <p>Captured HHX children.</p>
<% end %>
<%= render partial: "components/card", locals: {title: "Typed component", body: railshx_component_body} %>
```

## Type Safety

- `RailsComponent.of(CardView, ...)` checks that `CardView` exists and has
  `@:railsTemplate("...")`.
- `RailsComponent.of(CardView, ...)` has the type `Component<CardLocals>`, so
  the `locals={{...}}` object is checked against the view without an
  ascription. See [Locals Checks](#locals-checks).
- `Slot.content()` may only be used as the matching component slot local.
- `Slot` is opaque. Earlier releases declared it over `Dynamic`, so any value
  compiled in a slot local, and in a `<component>` call the compiler passed the
  captured children in its place without a word. Values other than a `String`
  are now rejected. A `String` still converts in major 1, with a deprecation
  warning; `-D reflaxe_ruby_strict_slots` makes it an error. In a `<component>`
  call the value is still ignored, so write `Slot.content()`.
- In a `<component>` call, a slot local other than `Slot.content()` (a
  `String`, `Slot.text(...)`, a slot forwarded from the enclosing partial) is
  a compile-time warning: the compiler passes the captured children in that
  local and drops the value, so the value never reaches the partial. The
  generated ERB does not change. `-D reflaxe_ruby_strict_slots` makes the
  warning an error. To pass the value itself, render the partial with
  `<partial>`.
- A partial rendered with `<partial>` instead of `<component>` has no captured
  children. Pass text to its slot local with `Slot.text("...")`; the value is
  an ordinary Ruby string, so ERB escapes it.
- The slot name must match a field in the locals object, so changing `"body"` to
  `"content"` without changing the locals contract fails during Haxe compile.
- Editors should complete `RailsComponent.of`, `Slot.content()`, and the locals
  fields at the call site, and `locals.*` inside the component partial.

### Locals Checks

`Component.of` reads the locals type from the view by the same rules as
[`Template.of`](railshx-typed-views.md#template-references-carry-the-locals-type).
The check applies to a `Component.of(...)` call in a `<component>` tag or in
`H.componentRef`:

| Mistake in `locals` | Result |
| --- | --- |
| A local that the view always reads is missing or misspelled | Compile error `RHX2009`. Rails raises `NameError` when it renders the partial. |
| A missing local that the view reads only sometimes, for example in one `<if>` branch, or never | Warning `RHX2009` |
| A local that the view does not declare | Warning `RHX2009`. Rails ignores the local. |
| A value of another type | Warning `RHX2009`. ERB prints an `Int` in place of a `String`; other uses can fail. |
| An object literal for a local whose field the view always reads | Compile error `RHX2034`. See [Structure-Typed Locals](railshx-typed-views.md#structure-typed-locals). |

The warnings do not change the generated ERB. They keep calls compiling that
earlier 1.x releases accepted and that Rails can render.
`-D reflaxe_ruby_strict_component_locals` makes each one a compile error.

The earlier form with an ascription,
`(RailsComponent.of(CardView, "body") : RailsComponent<CardLocals>)`, still
compiles to the same ERB. Haxe checks the locals against the ascribed type and
rejects every mismatch. An ascribed type that differs from the view follows the
table above. `RailsComponent<Dynamic>` is an explicit opt-out.

Three forms take the locals type from the call site:

- A view without `@:railsTemplateAst`, such as a raw ERB body.
- `Component.existing(...)`, `Component.external(...)`, and
  `Component.named(...)`, which name a file or a path.
- The low-level `HtmlNode.ComponentRef(...)` constructor. Use `<component>` or
  `H.componentRef`.

## Existing Rails Partials

For existing Rails-owned partials, use `Component.existing(...)` so the macro
checks the ERB file before compile succeeds. The slot name is also checked as a
safe Haxe/Ruby local identifier, so use a shared typed constant where the slot is
part of a reusable component contract:

```haxe
var card = (RailsComponent.existing("legacy/card", "body") : RailsComponent<CardLocals>);
```

If the file is not discoverable under `app/views` or `rails/app/views`, use a
lower-level explicit template/slot form only as an interop escape hatch:

```haxe
<component template=${Template.external("legacy/card")} slot="body" locals=${{title: title, body: Slot.content()}}>
	<p>Captured child content.</p>
</component>
```

## Smoke

Run the focused component lane:

```bash
npm run test:components
```

It verifies generated Rails output, Ruby syntax for generated support files,
wrong slot names, missing, undeclared, and wrongly typed locals, `Component.of` on non-template classes,
missing `Component.existing(...)` files, and unsafe component slot identifiers.

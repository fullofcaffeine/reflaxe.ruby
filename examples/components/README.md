# Components Example

A Rails partial used as a component, with typed locals and one slot.

## What It Shows

- `views/ComponentCardView.hx` is the component. It emits a normal
  `_card.html.erb` partial.
- `views/ComponentShellView.hx` calls it with `<component ...>`. The child
  markup is captured with `capture do ... end` and passed as the `body` local.
- `shared/CardSlots.hx` names the slot once.
- `CardTone` lists the card styles, and the `tone` local takes only these.

## The Mistake It Prevents

A component call that omits or misspells a local.

In a plain Rails app, `render partial:` with a missing local raises when the
partial renders.
(`npm run test:plain-rails-claims` checks this.)

Try it: in `ComponentShellView`, delete the `title:` line. The compile fails:

<!-- error: component-local-missing -->
```text
Object requires field title
... For function argument 'locals'
```

A misspelled card style does not compile either. Change `tone: Warm` to
`tone: Warn`:

<!-- error: component-tone-typo -->
```text
Identifier 'Warn' is not part of views.CardTone
```

In Rails, the card renders without its style, and nothing reports it.

A local that the component does not declare, or a value of another type, is a
warning: Rails can still render it. `-D reflaxe_ruby_strict_component_locals`
makes it an error.

## Run It

```bash
npm run test:components
```

The smoke test compiles the example, checks the generated Ruby, and compiles
the invalid fixtures in
`scripts/ci/component-smoke.js`. Each invalid fixture must fail.

To see the error yourself, make the edit above. Then use the compile command
in [`examples/README.md`](../README.md#compile-one-example) with
`-D reflaxe_ruby_rails`.

## Generated Output

The reviewed output is in `test/snapshots/m1/components`:

- `app/views/components/_card.html.erb`
- `app/views/components/show.html.erb`

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- `Component.of` takes the slot name as a String constant, so the plain literal
  `"body"` compiles in place of `CardSlots.body`. A wrong slot name still fails, because
  `Slot.content()` must match the named local.
- This example does not render the partials. The Rails runtime tests own that.

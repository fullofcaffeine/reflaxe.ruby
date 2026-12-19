# CI Script Agent Rules

Scope: `scripts/ci/**`. These rules add to the root `AGENTS.md`, whose "Testing Strategy" section holds the snapshot-first test principles; read it first. The example gate and todoapp browser-gate rules are in `examples/AGENTS.md`.

## Smoke Tests And Snapshot Coverage

- Every smoke test must have a clear reason to exist. If a smoke assertion only proves exact generated output shape, replace it with a snapshot or add snapshot coverage and reduce the smoke to the remaining non-snapshot checks. Keep the justification visible in docs or in a short script comment when the purpose is not obvious.
- When a surface currently relies mostly on smoke/runtime checks for generated-output confidence, add snapshot coverage or file a bead explaining why the output cannot be snapshotted yet. ActionCable, Turbo, generators, and adoption surfaces should be audited with this rule as they harden.

## Checks That Read Agent Guidance

- `sql-string-policy-check.js` requires `std/rails/AGENTS.md`, which holds the SQL/string rule, to name the typed, checked, and escape policy classes.
- `release-contracts-check.js` requires every workflow path that the root `AGENTS.md` names to exist.
- `change-impact-selector-check.js` asserts that a change to the root `AGENTS.md` selects the release-contracts shard.
- `rails-app-generator-smoke.js` checks the `AGENTS.md` and `CLAUDE.md` that `lib/hxruby/generators/app.rb` writes into a generated app, not the files in this repository.

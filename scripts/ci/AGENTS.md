# CI Script Agent Rules

Scope: `scripts/ci/**`. These rules add to the root `AGENTS.md`, whose "Testing Strategy" section holds the snapshot-first test principles; read it first. The example gate and todoapp browser-gate rules are in `examples/AGENTS.md`.

## Smoke Tests And Snapshot Coverage

- Every smoke test must have a clear reason to exist. If a smoke assertion only proves exact generated output shape, replace it with a snapshot or add snapshot coverage and reduce the smoke to the remaining non-snapshot checks. Keep the justification visible in docs or in a short script comment when the purpose is not obvious.
- When a surface currently relies mostly on smoke/runtime checks for generated-output confidence, add snapshot coverage or file a bead explaining why the output cannot be snapshotted yet. ActionCable, Turbo, generators, and adoption surfaces should be audited with this rule as they harden.

- A program that must not compile is a case in `test/fixtures/negative`, not a string in a script. `npm run test:negative` finds the cases and compares the complete diagnostics. `test/fixtures/negative/README.md` has the rules.

## CI Test Shards

- CI runs the `npm test` lanes as shards from `test-shards.json`. When you add, remove, or move a lane in `npm test`, change its entry at the same position in that manifest, or every shard refuses to start. Classify a lane as `sensitive` when Ruby runs anything the lane checks (generated Ruby, `ruby -c`, the runtime, a Ruby test, a Ruby generator or gem tool) and give the reason; sensitive lanes run on every CI Ruby branch. When in doubt, a lane is sensitive. A lane that reads what an earlier lane wrote must name it in `requires` and stay in the same shard. `npm run test:test-shards` checks all of this; `docs/testing-strategy.md` ("CI Test Shards") explains the split.

## Checks That Read Agent Guidance

- `sql-string-policy-check.js` requires `std/rails/AGENTS.md`, which holds the SQL/string rule, to name the typed, checked, and escape policy classes.
- `release-contracts-check.js` requires every workflow path that the root `AGENTS.md` names to exist.
- `change-impact-selector-check.js` asserts that a change to the root `AGENTS.md` selects the release-contracts shard.
- `rails-app-generator-smoke.js` checks the `AGENTS.md` and `CLAUDE.md` that `lib/hxruby/generators/app.rb` writes into a generated app, not the files in this repository.

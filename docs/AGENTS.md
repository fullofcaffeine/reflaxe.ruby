# Documentation Agent Rules

Scope: `docs/**`. These rules add to the root `AGENTS.md`; read it first. A rule that owns a document lives with the code or process that the document describes, so this file points to it.

## Documents Owned By A Rule

- `docs/plan.md`, `docs/railshx-roadmap.md`, `docs/railshx-post-core-roadmap.md`, `docs/railshx-production-readiness.md`: root `AGENTS.md`, "Quick Reference" and "Product Direction".
- `docs/reviews/**`, `docs/railshx-component-dependency-audit.md` and its machine inventory: root `AGENTS.md`, "External Review Evidence".
- `docs/railshx-escape-hatch-security-audit.md`: root `AGENTS.md`, "Cross-Cutting Design Rules".
- `docs/profiles.md`: root `AGENTS.md`, "Ruby Profile Contract".
- `docs/release-*.md`: root `AGENTS.md`, "Releases".
- `docs/ruby-ast-and-semantic-lowering.md`, `docs/ruby-ast-lowering-inventory.json`, `docs/ruby-compiler-rails-module-extraction.md`: `src/reflaxe/ruby/AGENTS.md`.
- `docs/ruby-extension-interop.md`: `std/AGENTS.md`.
- `docs/railshx-sql-string-policy.md`: `std/rails/AGENTS.md`.
- `docs/railshx-devisehx-design.md`: `std/devisehx/AGENTS.md`.

Checks read files in this directory. `npm run test:change-impact-explain -- --path docs/<file>` names the checks that a document change selects.

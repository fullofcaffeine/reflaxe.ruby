@AGENTS.md

## Claude Code notes

- `AGENTS.md` (imported above) is the authoritative project guidance. Claude
  Code does not load nested `AGENTS.md` files automatically: read the nearest
  one for every path you touch.
- The current plan is `docs/plan.md`; work is tracked in Beads (`bd`). Run the
  Beads preflight (`bd-toolchain check`, then `bd --readonly info --json`)
  before the first write in a session.
- A push to `main` publishes a release. Work on a branch, open a pull request,
  and leave merging to the owner.

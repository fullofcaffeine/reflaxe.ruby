# Tested-Commit Publication Workflow

Normal RubyHx publication is the final job of `.github/workflows/ci.yml`. This
follows the same tested-commit pattern as `haxe.rust`: version selection remains
ordinary Conventional Commit/SemVer policy, while workflow structure proves
that the commit being tagged and packaged is the commit whose gates succeeded.

## Authorization boundary

The release job is eligible only for a `push` to `refs/heads/main` in the
canonical `fullofcaffeine/reflaxe.ruby` repository. It declares all of these
same-run dependencies:

- locked dependency audit plus full-history Gitleaks scanning;
- Haxe formatting;
- Node.js compatibility on the minimum and current Node 22 patches and one
  Node 24 patch;
- every lane of the full compiler/examples/snapshots/package suite (`npm test`),
  as the legs of the `test` job: lanes that start Ruby on Ruby 3.3, 3.4, and
  4.0, and the other lanes once on Ruby 3.4 (see
  [CI test shards](testing-strategy.md#ci-test-shards));
- the interpreter-versus-Ruby differential lane on Ruby 3.4;
- RailsHx browser Playwright on Ruby 3.4;
- mandatory Rails runtime integration on Ruby 3.3, 3.4, and 4.0;
- RailsHx production dogfood on Ruby 3.4;
- release policy, workflow, reproducible-artifact contracts, and the single
  checksum-verified public `v0.4.0` upgrade/rollback rehearsal.

A matrix job is one dependency. GitHub reports one result for it, and that
result is `success` only when every leg succeeded.

The job condition includes `!cancelled()` to replace GitHub's implicit status
filter, then compares every named `needs.<job>.result` to `success`. A failed,
cancelled, skipped, or absent result therefore cannot publish, while an opaque
scheduler-level aggregate state cannot silently skip publication after every
declared dependency has independently reported success. Pull requests, feature
pushes, fork repositories, and manual events fail the same condition. Normal CI
intentionally has no `workflow_dispatch` or cross-workflow `workflow_run`
publication path.

Main workflow runs are not auto-cancelled because an older run may already be
inside its privileged publication job. Publication additionally uses the fixed
`release-${{ github.repository }}` concurrency group with cancellation disabled.
The existing-tag-only repair workflow uses this same group; it may resume a
draft associated with an existing immutable tag but never derives or creates a
new version.

## Privileged job

The workflow defaults to `contents: read`. Only the final release job receives
`contents: write`; issue and pull-request write permissions are not granted.
Semantic-release success/failure comments and released labels are disabled, so
publication does not need those broader permissions.

The privileged job checks out `${{ github.sha }}` with full history. That SHA
is also the source identity passed by semantic-release into temporary ZIP/gem
staging. It does not download artifacts, restore executable caches, or accept a
custom broad release token. setup-node's implicit package-manager cache is
explicitly disabled in this job. It runs `npm ci`, audits the lockfile again, and
rebuilds both upload candidates locally from the exact Git tree before tagging
and publishing through the scoped workflow token.

The GitHub plugin creates a draft and uploads all four reviewed assets. The
following locked exec hook resolves the local/origin tag, validates both
embedded package identities, compares GitHub asset metadata and freshly
downloaded bytes to the local candidates, and only then publishes the draft.
Publication must immediately report native immutability. Failures leave a draft
for the separate existing-tag-only repair workflow; completed releases are
verification-only. See `release-hosting-and-repair.md`.

## Exact release toolchain

Release-affecting tools are reviewed inputs rather than moving aliases:

| Input | Exact release value |
| --- | --- |
| Runner | `ubuntu-24.04` |
| Node.js | `22.23.1` |
| npm | `10.9.8` |
| Ruby | `3.4.10` |
| RubyGems | `3.6.9` |
| Haxe | `4.3.7` |
| lix | `17.0.3` |
| semantic-release | `25.0.8` |

All npm release dependencies use exact versions in `package.json` and
`package-lock.json`. Workflow actions use full 40-character commit SHAs. The
release job verifies Node, npm, Ruby, RubyGems, and Haxe versions before running
the locked semantic-release binary directly. Changing any pin is an ordinary
reviewed code change and must keep `npm audit` clean.

Semantic-release installs its npm-registry publisher as a default dependency
even though RubyHx's explicit plugin list does not use it. The checked-in
`scripts/release/semantic-release-npm-disabled` package is a fail-closed local
replacement for that unused publisher: it removes the unnecessary registry
toolchain, and every exported publication hook throws if configuration drift
ever selects it. GitHub Releases remains the only publication owner.

Immediately before the locked engine, the job runs the fail-closed historical
SemVer transition check documented in `release-version-policy.md`. It is a
one-time compatibility bridge for `v0.1.0-beta.2`: the derived local alias is
removed by the policy plugin before any tag push. Once `v0.1.0` exists, the
check is a no-op and all later releases use ordinary stable tag lineage.

The Haxe setup exports the locked local `node_modules/.bin` directory before
running lix. Haxe's installation hook invokes `lix` by name in a child process;
ordering the PATH setup first keeps clean hosted runners reproducible instead of
accidentally relying on a developer shell's existing PATH.

## Executable contract

Run:

```bash
npm run test:release-workflow
npm run ci:release-contracts
npm run test:public-upgrade
npm audit
```

The workflow gate simulates canonical main, PR, manual ref, feature branch,
fork, mismatched SHA, failed, cancelled, skipped, and missing-result cases. It
also checks the exact needs graph (the release job needs every gate job of the
workflow and the change-impact observer), permissions, concurrency, full-SHA
action pins, checkout ref/history, absence of cache/artifact imports, exact
toolchains, locked install command, and disabled release comments.

`ci:release-contracts` starts with `scripts/ci/release-contracts-check.js`.
That check reads machine sources: package metadata and lockfiles, the
semantic-release configuration, the workflows and Dependabot configuration
parsed as YAML, npm script wiring, the reference Gemfile and lock, and the file
lists in the release builders and package checks. Where a doc restates a
machine fact, such as the Rails or Prism version, the check compares the doc
with that fact. It also checks that each publication in
[Live Release Protocol Evidence](release-live-evidence.md) keeps its tested
SHA, both artifact digests, and its immutability state. Doc wording is pinned
only in one short table of statements that consumers rely on: the sole
distribution host, no registry publication, sidecar verification, the
dependency-free gem, the vulnerability-report channel, and release authority.
Other docs can be reworded or moved. The gate fails on them only when a doc
states a wrong version, names a missing workflow file, gives a registry install
command, or uses an em dash. The support-matrix
check owns toolchain versions, and the workflow gate owns the publication
graph, so the release-contracts check does not pin them again.

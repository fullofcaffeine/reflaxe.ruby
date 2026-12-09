# Reproducible Release Artifacts

RubyHx publishes two artifacts from one tested commit: the Reflaxe Haxelib ZIP
and the `hxruby` Ruby gem. This contract deliberately follows the established
`haxe.rust` release pattern: canonical Git input, fixed output paths,
deterministic bytes, SHA-256 metadata, and isolated consumer smoke tests. It
does not introduce a second SemVer algorithm. Ruby adds one necessary target
difference: RubyGems must also produce a deterministic gem alongside the ZIP.

## Source and identity

Both builders accept the selected version, canonical `v<SemVer>` tag, and full
tested commit SHA. They extract that SHA with `git archive`; they never collect
files from the checkout. Consequently, dirty tracked files and untracked files
cannot enter a release. Release-only identity is written in temporary staging:

- `haxelib.json`, `lib/hxruby/version.rb`, and the gem specification receive
  the selected version;
- `release-provenance.json` binds the version, tag, and full source SHA;
- tracked `0.0.0` development metadata remains byte-identical.

Release preparation additionally requires the supplied SHA to equal checked-out
`HEAD` and refuses any tracked diff. Normal publication enforces this inside
the final job of the same successful main-push workflow; see
`release-publication-workflow.md`.
The pre-tag preparation gate also reopens both artifacts and verifies embedded
version/tag/source provenance. After upload, the same identity contract checks
the origin tag, GitHub Release, asset metadata, and downloaded bytes before a
draft may become immutable; see `release-hosting-and-repair.md`.

## Fixed outputs

Release preparation empties `dist/` and must produce exactly:

| Local file | Hosted name |
| --- | --- |
| `dist/reflaxe.ruby-release.zip` | `reflaxe.ruby-<version>.zip` |
| `dist/reflaxe.ruby-release.zip.sha256.json` | `reflaxe.ruby-<version>.zip.sha256.json` |
| `dist/hxruby-release.gem` | `hxruby-<version>.gem` |
| `dist/hxruby-release.gem.sha256.json` | `hxruby-<version>.gem.sha256.json` |

Globs and version-derived local paths are intentionally forbidden. The JSON
sidecar records the exact local and hosted filename, byte count, SHA-256,
version, tag, and source SHA. It is uploaded with its artifact.

## Canonical bytes and content

The ZIP uses the same exactly pinned `fflate` `0.8.3` implementation and
canonical settings as `haxe.rust`: sorted safe UTF-8 paths, fixed timestamp,
Unix regular-file attributes, mode `0644`, and compression level 9. Directory
and file staging modes are normalized before packaging. Symlinks, special
files, duplicate paths, absolute paths, backslashes, empty segments, and path
traversal fail closed.

The gem is built from its isolated Git-derived staging directory with sorted
gemspec files, normalized modes, the source commit timestamp in
`SOURCE_DATE_EPOCH`, `TZ=UTC`, the C locale, and umask `022`. This removes
ambient timestamp, locale, timezone, staging-directory, and umask variation.
The release workflow pins Ruby `3.4.10` and RubyGems `3.6.9` alongside the
exact Node/npm/Haxe release toolchain.

Each artifact contains `artifact-manifest.json`. The manifest is the full
content contract, not an advisory inventory: every other regular file appears
once in sorted order with its exact path, byte count, SHA-256, and `0644` mode.
Verification rejects missing, altered, duplicate, extra, unsafe-mode, symlink,
or structurally unsafe content before consumer tests run.

## Distribution and consumer verification

GitHub Releases is currently the sole public distribution host for both
artifacts and both sidecars. The ZIP is a Haxelib-compatible package, but the
workflow does not publish it to the Haxelib registry. The gem is a
RubyGems-compatible package, but the workflow does not push it to
RubyGems.org. Registry publication would be a separate reviewed feature with
its own credentials, exact-same-bytes verification, recovery contract, and
documentation; consumers must not infer registry availability from the file
formats.

Download one artifact only with its adjacent sidecar. For example:

```bash
version=0.1.2
base="https://github.com/fullofcaffeine/reflaxe.ruby/releases/download/v${version}"
curl -fLO "${base}/hxruby-${version}.gem"
curl -fLO "${base}/hxruby-${version}.gem.sha256.json"
curl -fLO "${base}/reflaxe.ruby-${version}.zip"
curl -fLO "${base}/reflaxe.ruby-${version}.zip.sha256.json"

ruby -rjson -rdigest -e '
  artifact, sidecar_path = ARGV
  sidecar = JSON.parse(File.read(sidecar_path))
  abort "hosted filename mismatch" unless sidecar.fetch("hostedFilename") == File.basename(artifact)
  abort "byte count mismatch" unless sidecar.fetch("bytes") == File.size(artifact)
  abort "SHA-256 mismatch" unless sidecar.fetch("sha256") == Digest::SHA256.file(artifact).hexdigest
  puts "verified #{artifact} from #{sidecar.fetch("gitTag")} at #{sidecar.fetch("sourceSha")}"
' "hxruby-${version}.gem" "hxruby-${version}.gem.sha256.json"

ruby -rjson -rdigest -e '
  artifact, sidecar_path = ARGV
  sidecar = JSON.parse(File.read(sidecar_path))
  abort "hosted filename mismatch" unless sidecar.fetch("hostedFilename") == File.basename(artifact)
  abort "byte count mismatch" unless sidecar.fetch("bytes") == File.size(artifact)
  abort "SHA-256 mismatch" unless sidecar.fetch("sha256") == Digest::SHA256.file(artifact).hexdigest
  puts "verified #{artifact} from #{sidecar.fetch("gitTag")} at #{sidecar.fetch("sourceSha")}"
' "reflaxe.ruby-${version}.zip" "reflaxe.ruby-${version}.zip.sha256.json"
```

After verification, install locally with
`gem install ./hxruby-${version}.gem --no-document` and
`haxelib install ./reflaxe.ruby-${version}.zip --skip-dependencies`.

The two files together build both targets of a RailsHx app, with plain Haxe
and with lix. The ZIP is the Haxelib package `reflaxe.ruby`, which the server
build uses. The client libraries `railshx.client` and `genes` are not Haxelib
packages: their sources are in the gem, and `hxruby:install` writes
`haxe_libraries/*.hxml` files that point at the gem. lix reads those files.
With plain Haxe, the `hxruby:*` Rake tasks read them. For lix,
`hxruby:install` also writes `haxe_libraries/reflaxe.ruby.hxml`, which points
at the ZIP that `haxelib install` put in `.haxelib/` of the app. Genes needs
`helder.set` `0.3.1`, which neither file contains: `haxelib install helder.set
0.3.1` with plain Haxe, and lix downloads it. See
[Add RailsHx To An Existing Rails App](add-railshx-to-an-existing-app.md).

The gem has no runtime dependencies, so `gem install --local` also works. Rails
migration adoption is the one feature that needs another gem: add
`gem "prism", "1.9.0", group: :development` to the application Gemfile before
you use it. The parser checks that exact version when it runs. The
sidecar's `version`, `gitTag`, and `sourceSha` should match the release and tag
the consumer intended to trust. Native immutable releases and the protected
version tag keep that hosted identity from being silently replaced after
publication.

## Gates

Run the focused reproducibility and package-consumer gates with:

```bash
npm run test:release-artifacts
npm run test:haxelib-package
npm run test:gem-package
npm run test:release-consumer-install
npm run test:public-upgrade
```

The reproducibility gate performs two complete builds under different time
zones, temp directories, and umasks while package-owned dirty and untracked
checkout contaminants exist. It requires all four output files to be
byte-identical and exercises every fail-closed manifest/path rule. The Haxelib
test installs the exact ZIP into an isolated repository, compiles a consumer,
and executes its Ruby output. The gem test unpacks and installs the exact gem,
then exercises `hxruby` and its Rails task surface. Both validate the sidecar
and embedded manifest before consumption.

The consumer-install gate uses the two files together. It builds both with
the release builders, installs the gem and the ZIP in a Rails-shaped test
app, runs the install generator from the installed gem, and builds the server
target and the client target through the Rake tasks. It does this two times:
with plain Haxe and Haxelib, and with the lix `haxe` shim. It also proves
that a build without the installed ZIP names `reflaxe.ruby` and the install
command. The release-contracts CI job runs it; a toolchain that cannot run
there is an error. The gate starts no Rails process and no browser.

The public-upgrade gate is intentionally one representative baseline rather
than a version cross-product. It downloads the immutable `v0.4.0` ZIP and gem
from their public GitHub Release URLs, verifies their committed identities and
SHA-256 sidecars, upgrades Haxelib and ownership-manifest consumers to packages
built from the current Git tree, and rolls both back without changing
handwritten source. See [Public Contract](public-contract.md) for the ownership
and SemVer boundary this proves.

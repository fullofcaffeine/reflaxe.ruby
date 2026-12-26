# Add RailsHx To An Existing Rails App

This guide takes an existing Rails 8.1 application to its first typed Haxe
controller action and HHX view. Each step gives the command and the result to
expect. Your Ruby, ERB, routes, and layout stay as they are. The install adds
four lines to `config/importmap.rb` and changes no other file of yours.

**What this guide is based on.** The steps were first run by hand on
2026-12-04: release `v1.27.0`, a new Rails `8.1.4.1` application with one
scaffold, Ruby `3.4.10`, Haxe `4.3.7`, macOS on Apple Silicon. That trial
found that the install stopped halfway in an app with existing files. The
install was changed, and steps 4 to 8 were run again on 2026-12-08 from the
source tree, with Rails `8.1.4.1`. That run used a small test app, not a
full `rails new` app. Its layout, routes, import map, JavaScript, and
stylesheet files have the content that `rails new` writes. The outputs that
this guide quotes are from that second run.

Steps 4 to 8 describe the changed install. Release `v1.27.0` does not have
it: there, the generator stops at `app/javascript/application.js`. Use a
release whose notes list the change.

The first trial also found that the release files could not build the
browser target with plain Haxe, or the server target with lix. That was
changed too, and release `v1.27.0` does not have the change. A CI job now
installs the two release files in a test app and builds both targets, with
plain Haxe and with lix (`npm run test:release-consumer-install`). No CI job
runs this path from the release files to a Rails request. Where a step is
rough today, the guide says so and gives the correction that worked.

For a new application, or to see a complete Haxe-first app, use the
[RailsHx Skeleton And Todoapp Tutorial](railshx-skeleton-and-todoapp-tutorial.md)
instead.

## Before You Start

You need:

- A Rails 8.1 application in Git, with a clean working tree. Each step below
  then shows as a small diff that you can read and undo.
- Ruby 3.3, 3.4, or 4.0, and Bundler.
- Haxe `4.3.7` with `haxelib` on your `PATH`. `haxe -version` must print
  `4.3.7`. See [Haxe Versions](getting-started.md#haxe-versions). Plain Haxe
  and Haxe through [lix](https://github.com/lix-pm/lix.client) both work, with
  the same steps.
- Node.js `>= 22.14.0` on your `PATH`. The compile does not use it, but
  `hxruby:doctor` reports an error without it.

The exact versions are in the [Compatibility Matrix](compatibility-matrix.md).

## 1. Download And Verify The Release Files

RailsHx has two files, and both come from
[GitHub Releases](https://github.com/fullofcaffeine/reflaxe.ruby/releases)
only. Neither is on RubyGems.org or the Haxelib registry.

- `hxruby-<version>.gem`: the Rails generators, the Rake tasks, and the Ruby
  runtime helpers.
- `reflaxe.ruby-<version>.zip`: the compiler and the typed Haxe library.

Download both files and their `.sha256.json` sidecars, and verify them with
the commands in
[Reproducible Release Artifacts](release-artifacts.md#distribution-and-consumer-verification).
[Packages And Installation](packages-and-installation.md) explains what each
file contains.

Expected result: one `verified ...` line for each file, with the release tag
and the source commit.

## 2. Install The Gem

```bash
gem install ./hxruby-<version>.gem --no-document
```

Add this line to the `Gemfile`, with the version that you installed:

```ruby
gem "hxruby", "<version>"
```

```bash
bundle install
bin/rails generate --help | grep hxruby
```

Expected result: `bundle install` completes and `Gemfile.lock` contains
`hxruby (<version>)`. The last command lists the generators: `hxruby:adopt`,
`hxruby:controller`, `hxruby:install`, and seven more.

The gem is not on RubyGems.org. Bundler finds it because it is installed on
this machine. Each machine that runs `bundle install` for this app (a
teammate's laptop, CI, a deploy host) needs the same `gem install` step first.

The gem has no runtime dependencies. Its Railtie registers the `hxruby:*` Rake
tasks, so `bundle exec rake -T hxruby` lists them without more setup.

## 3. Install The Compiler

In the application root:

```bash
haxelib newrepo
haxelib install ./reflaxe.ruby-<version>.zip --skip-dependencies
haxelib list
```

Expected result: `haxelib list` prints `reflaxe.ruby: [<version>]`.

`haxelib newrepo` keeps the compiler in `.haxelib/` inside the application, so
it does not change other Haxe projects on the machine. Add `.haxelib/` to
`.gitignore`. Each machine that builds the app needs this step, as for the
gem.

With plain Haxe you can leave out `haxelib newrepo`. The install then goes to
your global Haxelib repository; that is the form in
[Packages And Installation](packages-and-installation.md). With lix, keep
`haxelib newrepo`: the file `haxe_libraries/reflaxe.ruby.hxml` from step 4
points at `.haxelib/` in the application.

The browser target needs one more library, which neither release file
contains. Typed controllers and views do not need it. With plain Haxe,
install it now if you plan to write Haxe client code:

```bash
haxelib install helder.set 0.3.1
```

With lix, do nothing: lix downloads `helder.set` on the first client build.
See [Client JavaScript And `hxruby:dev`](#client-javascript-and-hxrubydev).

## 4. Run The Install Generator

```bash
bin/rails generate hxruby:install
```

The generator checks every file that it wants to write before it writes the
first one. It does not replace a file that it did not write, with or without
`--force`.

The default route mode is `--routes auto`. Your app has a `config/routes.rb`,
so the routes stay Rails-owned; this is the same as `--routes rails`. In an
app with no routes file, `auto` adds a Haxe route source that emits
`config/routes.rb`.

Expected result in a default Rails 8.1 app: the generator completes with exit
status 0 and prints what it kept:

```text
[rails:app] Generated RailsHx app files in <app>
[rails:app] config/routes.rb stays Rails-owned (--routes rails). Add a route such as `get "railshx", to: "home#index"` to it, then run `bundle exec rake hxruby:gen:routes`.
[rails:app] Kept the Rails-owned app/views/layouts/application.html.erb. The starter controller renders inside it, and no Haxe layout was written.
[rails:app] Kept the existing app/javascript/application.js. After `bundle exec rake hxruby:compile:client` writes app/javascript/railshx/app.js, add this line to load the Haxe client: import "railshx/app"
[rails:app] Kept the existing app/assets/stylesheets/application.css. The starter styles for `.railshx-home` and `.railshx-card` were not installed.
[rails:app] Added the RailsHx client pins to config/importmap.rb. The rest of the file is unchanged.
```

A list of the `hxruby:*` commands follows. If your app has an `AGENTS.md`,
there is one more line:

```text
[rails:app] Kept the existing AGENTS.md. The RailsHx agent rules are in docs/railshx/agent_rules.md: add a line to AGENTS.md that tells agents to read that file.
```

An existing `CLAUDE.md` or `hxformat.json` is kept in the same way, with a line
that tells you what to add to it.

The generator changes one of your files. It adds these lines to the end of
`config/importmap.rb`:

```diff
 pin_all_from "app/javascript/controllers", under: "controllers"
+
+# RailsHx client modules (added by hxruby:install).
+pin "railshx/app", to: "railshx/app.js"
+pin_all_from "app/javascript/railshx", under: "railshx"
```

The pins have no effect until you compile Haxe client code. See
[Client JavaScript And `hxruby:dev`](#client-javascript-and-hxrubydev).

It writes these new files:

| File | Purpose |
| --- | --- |
| `build.hxml` | The server build: `-lib reflaxe.ruby`, `-D reflaxe_ruby_rails`, `-cp src_haxe`, and an `AppSources.include` line that compiles each class in `src_haxe`. |
| `build-client.hxml` | The optional browser build. See [Client JavaScript And `hxruby:dev`](#client-javascript-and-hxrubydev). |
| `haxe_libraries/*.hxml`, `.haxerc` | Where each Haxe library is: `reflaxe.ruby` in `.haxelib/`, and the client libraries `railshx.client` and `genes` in the hxruby gem. lix reads these files. With plain Haxe, the `hxruby:*` tasks read the client library files. |
| `src_haxe/controllers/HomeController.hx`, `src_haxe/views/HomeIndexView.hx` | A starter typed controller and HHX view. The view renders inside your layout. |
| `src_haxe/routes/Routes.hx` | The typed route helpers. Step 8 fills it from `rails routes`. |
| `src_haxe/client/Boot.hx` | A starter browser entrypoint. |
| `config/initializers/railshx_autoload.rb` | The Zeitwerk setup for the generated support directories. You do not edit `config/application.rb`. |
| `docs/railshx/agent_rules.md` | The rules and the commands for a coding agent, when your app already has an `AGENTS.md`. In an app with no `AGENTS.md`, the generator writes the rules to a new `AGENTS.md` and does not write this file. |
| `CLAUDE.md` | A short file that imports the agent rules for Claude Code. Written only if your app has none. |
| `hxformat.json` | Tells the Haxe formatter, also the one of an editor, to leave out the HHX views. It breaks their `<>...</>` markup. Written only if your app has none. |
| `docs/railshx/gem_layers.md`, `docs/railshx/hotwire.md` | Short notes for the app. |
| `lib/tasks/hxruby.rake` | Loads the `hxruby:*` tasks. The gem's Railtie registers them too. |
| `bin/railshx-dev`, `bin/railshx-prod`, `Procfile.railshx.dev` | Wrappers for `bundle exec rake hxruby:dev` and `bundle exec rake hxruby:production`. |
| `.railshx/manifest.json` | The record of which files RailsHx wrote, with a checksum for each. |

The manifest has two jobs. It stops a generator from replacing a file that
RailsHx did not write. It also lists the compiled output, so that
`hxruby:check` and `hxruby:clean` know which files the compiler owns.

The generator writes no Haxe layout and no Haxe route source, because your
app has `app/views/layouts/application.html.erb` and `config/routes.rb`.

Three cases to know:

- **A second run changes nothing.** Starter sources are written once. After
  you edit one, a later run prints `Kept the existing
  src_haxe/controllers/HomeController.hx.` and leaves it.
- **A file of yours has the name of a file in the table.** For example, your
  app has its own `lib/tasks/hxruby.rake`. The generator stops before it
  writes a file, with exit status 1:

  ```text
  RailsHx install stopped before it wrote a file. 1 existing path(s) are in the way:
    Refusing to overwrite non-RailsHx-owned file <app>/lib/tasks/hxruby.rake.
  Move each file aside, or re-run with --force to replace RailsHx scaffold files. --force never replaces a Rails-owned file such as app/javascript/application.js.
  ```

  Move the file aside and run the generator again.
- **`--force`.** It lets the generator replace a file that has a name from
  the table. It never replaces `application.js`, `application.css`,
  `config/importmap.rb`, your layout, `config/routes.rb`, `AGENTS.md`,
  `CLAUDE.md`, or `hxformat.json`.

Check the setup:

```bash
bundle exec rake hxruby:doctor
```

Expected result: `INFO` lines for hxruby, Ruby, Haxe `4.3.7`, Node.js, Rails,
the build file, and the manifest, and a last line `[hxruby:doctor] OK`. A
platform other than Ubuntu 24.04 on x86_64 gives a `WARN` line; that is a
statement about what CI tests.

## 5. Compile The Starter

```bash
bundle exec rake hxruby:check ZEITWERK=1
```

Expected result: the Haxe compile, one `Syntax OK` line for each Ruby file in
the app, and these last lines:

```text
bin/rails zeitwerk:check
[hxruby:check] ruby -c checked 11 generated Ruby files
Hold on, I am eager loading the application.
All is good!
[hxruby:check] OK
```

The compile wrote the starter controller and view as ordinary Rails files.
Step 7 lists them. None of your files changed.

**Restart Rails after this first compile.** The initializer adds
`app/lib/railshx/generated` to the autoload paths only if the directory
exists when Rails boots, and the first compile creates it. A Rails server
that was already running does not see it until you restart it.

Apps that added autoload lines for RailsHx to `config/application.rb` by
hand, from an earlier version of this guide, can keep them.

### What An Ownership Error Looks Like

The compiler never replaces a Rails-owned file unless you tell it to. If a
Haxe class emits a controller, model, or view path that your app already has,
the compile stops and writes nothing. For example, in an app that has its own
`app/controllers/home_controller.rb`, the command above prints:

<!-- error: starter-controller-owned ownership-summary -->
```text
src_haxe/controllers/HomeController.hx:9: lines 9-13 : [RHX2020] RailsHx refuses to overwrite non-owned Rails artifact app/controllers/home_controller.rb. The file exists, is not listed in .railshx/manifest.json, and has no RailsHx generated header. Keep it Rails-owned and remove or rename the Haxe source that emits this path, or move/delete the file. To replace it and take RailsHx ownership, compile once with -D railshx_force_output_ownership (see docs/railshx-generated-artifact-ownership.md).
[RHX2021] RailsHx output ownership check failed for 1 file(s); no output was written.
```

[Generated Artifact Ownership](railshx-generated-artifact-ownership.md) gives
the three ways to correct it. In this guide you keep the Rails file and
rename the Haxe class.

## 6. Write The First Typed Slice

The slice is one controller action that calls an existing Ruby class and
renders one HHX view inside your existing layout. The example uses this
service; use one of your own classes if you have one:

```ruby
# app/services/price_formatter.rb (existing, Rails-owned)
class PriceFormatter
  def self.call(cents)
    format("$%.2f", cents / 100.0)
  end
end
```

**6a. Generate a typed contract for the Ruby class.**

```bash
bin/rails generate hxruby:adopt --service PriceFormatter --service-source app/services/price_formatter.rb
```

Expected result: a new `src_haxe/interop/PriceFormatter.hx`. The generator
reads the Ruby file with Ripper and does not run it. It cannot know the types,
so it writes `Dynamic` and a review comment:

```haxe
@:native("PriceFormatter")
extern class PriceFormatter {
	// Inferred from Ruby source; tighten Dynamic types after review.
	public static function call(cents:Dynamic):Dynamic;
}
```

Change the signature to the real types:

```haxe
	public static function call(cents:Int):String;
```

An `extern` class emits no Ruby. The generated code calls your
`PriceFormatter` directly. If the class has RBS or YARD types, the generator
can use them: see [Gradual Adoption](railshx-gradual-adoption.md).

**6b. Replace `src_haxe/controllers/HomeController.hx`.** The starter
controller already renders `HomeIndexView` inside your layout. This version
adds the call to your Ruby class and one more local.

```haxe
package controllers;

import interop.PriceFormatter;
import rails.macros.ControllerDsl.*;
import views.HomeIndexView;

@:railsController
class HomeController extends rails.action_controller.Base {
	public function index():Void {
		// No layout option: Rails uses your existing application layout.
		renderView(HomeIndexView, {
			appName: "MyApp",
			price: PriceFormatter.call(1299)
		});
	}
}
```

**6c. Replace `src_haxe/views/HomeIndexView.hx`.**

```haxe
package views;

import rails.action_view.HtmlNode;

// Each parameter of `render` is a local. The controller must pass exactly these.
// The compiler emits app/views/controllers/home/index.html.erb.
@:railsTemplate("controllers/home/index")
class HomeIndexView {
	public static function render(appName:String, price:String):HtmlNode {
		return <section>
			<h1>${appName} formats ${price} through typed Haxe.</h1>
		</section>;
	}
}
```

You do not register the new classes. `build.hxml` compiles each class in
`src_haxe`, as Rails loads each file in `app/`.

If your app already has a `HomeController` or `app/views/controllers/home`,
rename the Haxe class and the template path. The ownership error from step 5
tells you when a path collides.

## 7. Compile And Check

```bash
bundle exec rake hxruby:check ZEITWERK=1
```

Expected result: the Haxe compile, one `Syntax OK` line for each Ruby file in
the app, and these last lines:

```text
bin/rails zeitwerk:check
[hxruby:check] ruby -c checked 12 generated Ruby files
[hxruby:check] INFO: 3 scaffolded file(s) edited and 0 removed since generation; they are user-owned, so this is not drift
Hold on, I am eager loading the application.
All is good!
[hxruby:check] OK
```

The `INFO` line is about the three generator-written Haxe files that you
edited in step 6. A generator writes a source file once, and then the file
is yours: you can edit it or delete it, and the check only counts it. Do not
edit `src_haxe/routes/Routes.hx` by hand. Step 8 regenerates it, and after
that a hand edit is an error in `hxruby:check`.

The compile wrote these files. All of them have a generated header or a
manifest entry, and none of them existed before step 5:

- `app/controllers/home_controller.rb`
- `app/views/controllers/home/index.html.erb`
- `app/lib/railshx/runtime/hxruby/core.rb`
- `run.rb` and `_GeneratedFiles.json` in the application root

The controller is ordinary Rails:

```ruby
# Generated by reflaxe.ruby
# Rails controller output; Zeitwerk path should match the Ruby constant.
require "action_controller/railtie"
class HomeController < ApplicationController
  def index()
    self.render(template: "controllers/home/index", locals: {app_name: "MyApp", price: PriceFormatter.call(1299)})
  end
end
```

Now make a mistake on purpose. In `HomeController.hx`, change
`PriceFormatter.call(1299)` to `PriceFormatter.call("12.99")` and run
`bundle exec rake hxruby:check` again. The compile stops at that line with
`String should be Int`<!-- error: service-argument-type -->, and no file changes. Undo the edit.

## 8. Add The Route And Open The Page

The routes stay in Ruby. Add one line to `config/routes.rb`:

```ruby
get "railshx", to: "home#index"
```

Then refresh the typed route helpers:

```bash
bundle exec rake hxruby:gen:routes
```

Expected result: `src_haxe/routes/Routes.hx` now has one typed method for each
Rails route helper, for example `Routes.railshxPath()` and
`Routes.postPath(id)`. Rails names the helpers; the task reads `rails routes`.
Run it again each time the Rails routes change.

Start Rails as you normally do and open `/railshx`. The page shows the
heading from the HHX view inside your existing layout:
`MyApp formats $12.99 through typed Haxe.`

## 9. The Development Loop

Run the watcher in one terminal, and Rails in another, as before:

```bash
bundle exec rake hxruby:watch
```

Expected result:

```text
[hxruby] Compile server for the server target is ready on 127.0.0.1:<port> (pid <pid>, haxe on PATH).
[hxruby:watch] Building server (build.hxml)...
[hxruby] rebuilt the server target in 2893 ms (server)
[hxruby:watch] Watching server inputs every 0.1s; debounce 0.05s.
```

Save a Haxe file, and the watcher prints one line for the rebuild, for example
`[hxruby] rebuilt the server target in 390 ms (server)`. Rails reloads the
changed Ruby and ERB on the next request. A failed rebuild prints the compile
error and the watcher keeps running.

What to know:

- **The managed compile server.** The watcher starts a Haxe compile server
  (`haxe --wait`), uses it for each rebuild, and stops it on exit. The first
  build is a full compile; later builds are much shorter. The times above are
  from this small app. [What To Expect](getting-started.md#what-to-expect) has
  the times for a larger app.
- **`HXRUBY_NO_SERVER=1`** makes each rebuild a direct compile. If the server
  has a problem, the watcher falls back to a direct compile by itself and the
  line ends with `(direct: <reason>)`.
- **One-shot tasks** (`hxruby:compile`, `hxruby:check`) always compile
  directly.
- **`hxruby:dev`** is the one-command loop: it builds, starts `bin/rails
  server`, and runs the watcher. It also builds the browser target, so it
  needs the setup in the next section.

[RailsHx Development Loop](railshx-development-loop.md) has the watcher
settings and the compile server details.

Use these commands in an app that has no Haxe client code:

| Goal | Command |
| --- | --- |
| Compile once | `bundle exec rake hxruby:compile` |
| Compile and syntax-check | `bundle exec rake hxruby:check` |
| Compile, then run a Rails task | `bundle exec rake hxruby:rails TASK=test` |
| Compile, then migrate | `bundle exec rake hxruby:db:migrate` |
| Rebuild on each save | `bundle exec rake hxruby:watch` |

## Client JavaScript And `hxruby:dev`

Haxe-authored browser code is optional. Your app needs none of it for typed
controllers and views.

`hxruby:dev`, `hxruby:start`, `hxruby:test`, `hxruby:production`,
`hxruby:watch:all`, and `hxruby:compile:client` also compile
`build-client.hxml`. That build names three libraries:

| Library | Where it is | Plain Haxe | lix |
| --- | --- | --- | --- |
| `railshx.client` | The hxruby gem | The `hxruby:*` tasks read `haxe_libraries/railshx.client.hxml`. | lix reads the same file. |
| `genes` | The hxruby gem | The `hxruby:*` tasks read `haxe_libraries/genes.hxml`. | lix reads the same file. |
| `helder.set` | The Haxelib registry | `haxelib install helder.set 0.3.1` (step 3) | lix downloads it. |

Compile the browser target:

```bash
bundle exec rake hxruby:compile:client
```

Expected result: `app/javascript/railshx/app.js` and the modules that it
imports, below `app/javascript/railshx/`.

Use the `hxruby:*` tasks for this build. They tell Haxe where the gem is.
`haxe build-client.hxml`, run by hand with plain Haxe, stops with
`Library railshx.client is not installed`. Do not run the `haxelib install
railshx.client` command that the message gives; no such package is published.

With lix, the `.haxerc` file that the generator wrote selects Haxe `4.3.7` and
makes `haxe_libraries/` the only library source. The server build then uses
`haxe_libraries/reflaxe.ruby.hxml`, which points at the package from step 3:

```hxml
-cp ${SCOPE_DIR}/.haxelib/reflaxe,ruby/<version with commas, for example 1,27,0>/src/
-D reflaxe.ruby=<version>
```

The file has the version of the gem that wrote it. After you install a newer
gem and ZIP, run `bin/rails generate hxruby:install` again to write it for
the new version.

If a library is missing, the task names it and gives the command. For
example, with plain Haxe and no `helder.set`:

```text
Error: Cannot process [helder.set]: Library helder.set is not installed : run 'haxelib install helder.set'
[hxruby] The Haxe library helder.set is not installed. Run: haxelib install helder.set 0.3.1
```

Both builds were run with plain Haxe and with lix on 2026-12-08, from release
files that were built from the source tree. The lix run used a machine that
already had `helder.set` in its lix cache.

The install in step 4 already added the two pins to `config/importmap.rb`.
One manual step remains, because the generator kept your `application.js`.
After `bundle exec rake hxruby:compile:client` writes
`app/javascript/railshx/app.js`, add this line:

```js
// app/javascript/application.js
import "railshx/app"
```

With the line added, the import map of the page lists `railshx/app` and each
compiled module below `railshx/`. This guide did not load the page in a
browser.

[Client JavaScript And Genes](railshx-client-javascript.md) describes the
client build.

## What Stays Rails-Owned

- **Every file that RailsHx did not write.** The generators and the compiler
  refuse to replace it. Ownership is decided for each file by
  `.railshx/manifest.json` and the generated header.
- **Routes.** `config/routes.rb` stays Ruby. Haxe reads the route helpers
  through `hxruby:gen:routes`.
- **Layouts and ERB.** Render an existing partial from HHX through
  `Template.existing("path")` with a typed locals contract. The compile fails
  if the ERB file is missing.
- **Ruby classes.** Call them through `extern` contracts, as in step 6.
  Existing Ruby and ERB can call generated Haxe classes and render generated
  partials like other Rails code.
- **Models.** `bin/rails generate hxruby:adopt --schema --models Post` writes
  `src_haxe/models/Post.hx` from `db/schema.rb`. If your app has
  `app/models/post.rb`, the file is a Rails-owned model contract:
  `@:railsModel("posts") extern class Post`. Haxe controllers and views get
  typed columns, `Post.f.title` field refs, and typed queries such as
  `Post.where({title: "Hello"})`. The compile emits no `app/models/post.rb`,
  and your Ruby model stays as it is. If the app has no `app/models/post.rb`,
  the generator writes a normal Haxe model, and the compile creates the Ruby
  file. [Gradual Adoption](railshx-gradual-adoption.md#rails-owned-models)
  shows how to declare associations and Ruby methods on the contract.
- **Migrations, tests, assets, and boot.** Rails runs them. The `hxruby:*`
  tasks compile first and then call the Rails task.

[Gradual Adoption](railshx-gradual-adoption.md) covers each boundary, and
[`examples/rails_interop_app`](../examples/rails_interop_app) is a small app
that uses all of them.

Do not edit a generated file. Change the Haxe source and compile again. A
compile replaces a compiled file that you edited by hand. `hxruby:check`
looks for such edits before it compiles, and stops with the file still on
disk, so you can move the change into the Haxe source first.

`bundle exec rake hxruby:clean` removes compiled output only. It keeps your
Haxe sources, `build.hxml`, `.haxerc`, the agent rules, and every Rails-owned
file. `DRY_RUN=1` lists the files first and removes nothing:

```bash
bundle exec rake hxruby:clean DRY_RUN=1
```

```text
[hxruby:clean] would remove app/controllers/home_controller.rb
[hxruby:clean] would remove app/lib/railshx/runtime/hxruby/core.rb
[hxruby:clean] would remove app/views/controllers/home/index.html.erb
[hxruby:clean] would remove run.rb
[hxruby:clean] dry run: would remove 4 generated output files under <app>; scaffolded sources and config are kept
```

The next compile writes those files again.

## When Something Fails

| What you see | What to do |
| --- | --- |
| `RailsHx install stopped before it wrote a file` and `Refusing to overwrite non-RailsHx-owned file ...` from the install generator | A file of yours has the name of a file that the generator writes, such as `build.hxml` or `lib/tasks/hxruby.rake`. Nothing was written. See step 4. |
| `RailsHx refuses to overwrite non-owned Rails artifact ...`<!-- error: controller-file-owned --> from the compile | A Haxe class emits a path that your app has. See step 5. |
| `RailsHx refuses to overwrite Rails-owned migration db/migrate/...`<!-- error: migration-file-owned --> from the compile | A Haxe migration emits the path of a migration that Rails owns. Rename or remove the Haxe migration, or hand the Rails migration to RailsHx with `bin/rails generate hxruby:adopt --migrations --from <file> --dry-run`, then `--transfer` with the reviewed digests. See [Ownership transfer](railshx-migration-adoption-authority.md#ownership-transfer). |
| `manifest output checksum drifted` or `manifest output is missing` | A compiled file or the routes extern changed outside RailsHx. For a compiled file, change the Haxe source and compile again. For `src_haxe/routes/Routes.hx`, undo the hand edit, or run `bundle exec rake hxruby:gen:routes FORCE=1` (or `bin/rails generate hxruby:routes --force`) to write it again from `rails routes`. |
| `Invalid RailsHx manifest .railshx/manifest.json: ...` | An entry of the file that lists the generated files is not valid, for example after a merge. The message names the entry and says what to do. |
| `[hxruby:check] INFO: ... scaffolded file(s) edited ...` | Not a failure. You edited or deleted files that a generator wrote once. See step 7. |
| `Library railshx.client is not installed` | You ran `haxe build-client.hxml` by hand with plain Haxe, or the gem is older than this guide. Use `bundle exec rake hxruby:compile:client`. See [Client JavaScript And `hxruby:dev`](#client-javascript-and-hxrubydev). |
| `Library helder.set is not installed` | Run `haxelib install helder.set 0.3.1`. See step 3. |
| `Library reflaxe.ruby is not installed` | The `haxe` on your `PATH` does not see the package from step 3. The task prints a `[hxruby]` line with the install command. Run `haxelib list` in the application root to see what is installed. |
| The compile stops with status 244 | The lix `haxe` command stopped before the compiler started. The task prints a `[hxruby]` line that names the library. If `haxe_libraries/reflaxe.ruby.hxml` is missing, run `bin/rails generate hxruby:install`. If it points at a directory that does not exist, do step 3 again in the application root, with `haxelib newrepo`. |
| `Refusing to overwrite non-RailsHx-owned file .../haxe_libraries/reflaxe.ruby.hxml` | You wrote that file by hand for an earlier release. Move it aside and run the install generator again. |
| A Haxe compile error with a file, a line, and a character range | Correct the first error, in the Haxe source. [Working With Coding Agents](agent-workflow.md#how-to-read-a-diagnostic) explains the format and the common slips. |
| A Rails error or backtrace in a generated `.rb` or `.erb` file | The Haxe line comes after the Ruby line. Correct it there. See [Debugging Generated Applications](debugging.md). |

`bundle exec rake hxruby:doctor` is the first command to run when the setup
looks wrong. It also names each Haxe library that the build needs and cannot
find, with the command that installs it. After an update of the gem, it warns when
the build still uses the compiler of another release. It changes nothing.

## Next Steps

- [Typed Views And HHX](railshx-typed-views.md): tags, locals, partials, and
  forms.
- [Controller Guide](railshx-controller-guide.md): params, redirects, and
  lifecycle hooks.
- [Generator Workflows](railshx-generator-workflows.md): every `hxruby:*`
  generator and task.
- [Working With Coding Agents](agent-workflow.md): the edit-check-fix loop.
  The generated `docs/railshx/agent_rules.md` (or the generated `AGENTS.md`,
  in an app that had none) gives the same rules to an agent in your app.

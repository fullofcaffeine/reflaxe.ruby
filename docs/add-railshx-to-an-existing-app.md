# Add RailsHx To An Existing Rails App

This guide takes an existing Rails 8.1 application to its first typed Haxe
controller action and HHX view. Each step gives the command and the result to
expect. Your Ruby, ERB, routes, and layout stay as they are.

**What this guide is based on.** The steps were run by hand on 2026-12-04:
release `v1.27.0`, a new Rails `8.1.4.1` application with one scaffold, Ruby
`3.4.10`, Haxe `4.3.7`, macOS on Apple Silicon. No CI job runs this path from
the release files to a Rails request. Where a step is rough today, the guide
says so and gives the correction that worked.

For a new application, or to see a complete Haxe-first app, use the
[RailsHx Skeleton And Todoapp Tutorial](railshx-skeleton-and-todoapp-tutorial.md)
instead.

## Before You Start

You need:

- A Rails 8.1 application in Git, with a clean working tree. Each step below
  then shows as a small diff that you can read and undo.
- Ruby 3.3, 3.4, or 4.0, and Bundler.
- Haxe `4.3.7` with `haxelib` on your `PATH`. `haxe -version` must print
  `4.3.7`. See [Haxe Versions](getting-started.md#haxe-versions).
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
`.gitignore`. Without `haxelib newrepo`, the install goes to your global
Haxelib repository; that is the form in
[Packages And Installation](packages-and-installation.md).

## 4. Run The Install Generator

```bash
bin/rails generate hxruby:install --routes rails
```

`--routes rails` keeps `config/routes.rb` Rails-owned. The default,
`--routes haxe`, adds a Haxe route source that emits `config/routes.rb`; do not
use it for an app that already has routes.

**Expected result in a default Rails 8.1 app: the generator writes the Haxe
side and then stops.** It exits with a Ruby error and a backtrace. The first
line of the error ends with:

```text
Refusing to overwrite non-RailsHx-owned file <app>/app/javascript/application.js. Re-run with --force only if you intend to take ownership.
```

This is the ownership rule and not a broken install. The generator does not
replace a file that it did not write. At that point it has written:

| File | Purpose |
| --- | --- |
| `build.hxml` | The server build: `-lib reflaxe.ruby`, `-D reflaxe_ruby_rails`, `-cp src_haxe`, `-main Main`. |
| `build-client.hxml`, `haxe_libraries/*.hxml`, `.haxerc` | The optional browser build. See [Client JavaScript And `hxruby:dev`](#client-javascript-and-hxrubydev). |
| `AGENTS.md` | The rules and the commands for a coding agent that works in this app. |
| `src_haxe/Main.hx` | The compile entrypoint. It names each Haxe class to compile. |
| `src_haxe/controllers/HomeController.hx`, `src_haxe/views/HomeIndexView.hx` | A starter typed controller and HHX view. |
| `src_haxe/views/ApplicationLayoutView.hx` | A starter Haxe layout. You delete it in step 6. |
| `src_haxe/routes/Routes.hx` | The typed route helpers. Step 8 fills it from `rails routes`. |
| `src_haxe/client/Boot.hx` | A starter browser entrypoint. |
| `docs/railshx/gem_layers.md`, `docs/railshx/hotwire.md` | Short notes for the app. |
| `.railshx/manifest.json` | The record of which files RailsHx wrote, with a checksum for each. |

It has not written these files, and you do not need them for this guide:

- `app/javascript/application.js`, `app/assets/stylesheets/application.css`,
  and `config/importmap.rb`. Your versions stay. The generated versions add
  the Haxe client module and replace the stylesheet with starter styles.
- `lib/tasks/hxruby.rake`. The gem already registers the tasks.
- `bin/railshx-dev`, `bin/railshx-prod`, and `Procfile.railshx.dev`. They are
  wrappers for `bundle exec rake hxruby:dev` and
  `bundle exec rake hxruby:production`.

Two cases to know:

- **Your app already has an `AGENTS.md`.** The generator stops at that file,
  after `build.hxml`, `build-client.hxml`, and `.haxerc`. Move your file
  aside, run the generator, then merge your text into the generated file.
- **`--force`.** It writes every file, and it replaces your
  `application.js`, `application.css`, `config/importmap.rb`, and `AGENTS.md`.
  Use it only on a committed tree, and restore your content from the diff.

Check the setup:

```bash
bundle exec rake hxruby:doctor
```

Expected result: `INFO` lines for hxruby, Ruby, Haxe `4.3.7`, Node.js, and
Rails, and a last line `[hxruby:doctor] OK`. A platform other than Ubuntu
24.04 on x86_64 gives a `WARN` line; that is a statement about what CI tests.

## 5. See The Ownership Check Work

```bash
bundle exec rake hxruby:check
```

Expected result: the compile stops, and it writes nothing:

```text
src_haxe/views/ApplicationLayoutView.hx:11: lines 11-30 : RailsHx refuses to overwrite non-owned Rails artifact app/views/layouts/application.html.erb. ...
RailsHx output ownership check failed for 1 file(s); no output was written.
```

The starter Haxe layout would emit `app/views/layouts/application.html.erb`,
and your app already has that file. The compiler never replaces a Rails-owned
file unless you tell it to. You see the same error if a Haxe class emits
a controller, model, or view path that your app already has.
[Generated Artifact Ownership](railshx-generated-artifact-ownership.md) gives
the three ways to correct it. Here you keep the Rails file.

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

**6a. Delete the starter layout.** Your layout stays Rails-owned.

```bash
rm src_haxe/views/ApplicationLayoutView.hx
```

**6b. Generate a typed contract for the Ruby class.**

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

**6c. Replace `src_haxe/controllers/HomeController.hx`.**

```haxe
package controllers;

import interop.PriceFormatter;
import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.HomeIndexView;

// The locals that the view needs. The controller must pass exactly these.
typedef HomeIndexLocals = {
	var appName:String;
	var price:String;
}

@:railsController
class HomeController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		// No layout argument: Rails uses your existing application layout.
		ViewMacro.renderTemplate(this, (Template.of(HomeIndexView) : Template<HomeIndexLocals>), {
			appName: "MyApp",
			price: PriceFormatter.call(1299)
		});
	}
}
```

**6d. Replace `src_haxe/views/HomeIndexView.hx`.**

```haxe
package views;

import controllers.HomeController.HomeIndexLocals;
import rails.action_view.HtmlNode;

// A typed HHX view. The compiler emits app/views/controllers/home/index.html.erb.
@:railsTemplate("controllers/home/index")
@:railsTemplateAst("render")
class HomeIndexView {
	public static function render(locals:HomeIndexLocals):HtmlNode {
		return <section>
			<h1>${locals.appName} formats ${locals.price} through typed Haxe.</h1>
		</section>;
	}
}
```

**6e. Replace `src_haxe/Main.hx`.** It no longer names the deleted layout.

```haxe
import controllers.HomeController;
import views.HomeIndexView;

// The compile entrypoint. A class that nothing here reaches is not compiled.
class Main {
	static function main() {
		var controller:HomeController = null;
		var home:Class<HomeIndexView> = HomeIndexView;
		Sys.println(controller == null);
		Sys.println(home != null);
	}
}
```

If your app already has a `HomeController` or `app/views/controllers/home`,
rename the Haxe class and the template path. The ownership check from step 5
tells you when a path collides.

## 7. Compile And Check

**7a. Release the edited Haxe files from the manifest.** The generators
record each file that they write, with a checksum, in
`.railshx/manifest.json`. That includes the Haxe sources that you edited and
deleted in step 6. `hxruby:check` treats a changed or missing recorded file as
a failure:

```text
[hxruby:check] ERROR: manifest output checksum drifted: src_haxe/controllers/HomeController.hx (...)
[hxruby:check] ERROR: manifest output is missing: src_haxe/views/ApplicationLayoutView.hx (...)
[hxruby:check] generated artifact validation failed
```

Those Haxe files are your source now. Remove their entries from the `outputs`
list in `.railshx/manifest.json`. You can edit the file by hand, or run this
in the application root. It removes the entry of each `.hx` file that you
changed or deleted, and no other entry:

```bash
ruby -rjson -rdigest -e '
  path = ".railshx/manifest.json"
  manifest = JSON.parse(File.read(path))
  manifest["outputs"].reject! do |entry|
    file = entry["output"]
    file.end_with?(".hx") && (!File.file?(file) || Digest::SHA256.file(file).hexdigest != entry["sha256"])
  end
  File.write(path, JSON.pretty_generate(manifest) + "\n")
'
```

Do this again after you edit another generator-written Haxe file for the
first time. Do not edit `src_haxe/routes/Routes.hx` by hand; step 8
regenerates it.

**7b. Tell Zeitwerk about the generated support directory.** The compiler
writes support classes such as `Main` to `app/lib/railshx/generated`, and a
copy of the runtime helpers to `app/lib/railshx/runtime`. Rails autoloads
`app/lib`, so without this step it expects `Railshx::Generated::Main`, and
`zeitwerk:check` and a production boot fail. Add these lines inside the
`Application` class in `config/application.rb`:

```ruby
    # RailsHx: the generated support classes are top-level constants.
    config.autoload_paths << Rails.root.join("app/lib/railshx/generated")
    config.eager_load_paths << Rails.root.join("app/lib/railshx/generated")
    # The hxruby gem already loads the runtime helpers.
    Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
```

**7c. Run the check.**

```bash
bundle exec rake hxruby:check ZEITWERK=1
```

Expected result: the Haxe compile, one `Syntax OK` line for each Ruby file in
the app, `All is good!` from `zeitwerk:check`, and a last line
`[hxruby:check] OK`.

The compile wrote these files. All of them have a generated header or a
manifest entry, and none of them existed before:

- `app/controllers/home_controller.rb`
- `app/views/controllers/home/index.html.erb`
- `app/lib/railshx/generated/main.rb` and `app/lib/railshx/runtime/hxruby/core.rb`
- `run.rb` and `_GeneratedFiles.json` in the application root

The controller is ordinary Rails:

```ruby
class HomeController < ApplicationController
  def index()
    self.render(template: "controllers/home/index", locals: {app_name: "MyApp", price: PriceFormatter.call(1299)})
  end
end
```

Now make a mistake on purpose. In `HomeController.hx`, change
`PriceFormatter.call(1299)` to `PriceFormatter.call("12.99")` and run
`bundle exec rake hxruby:check` again. The compile stops at that line with
`String should be Int`, and no file changes. Undo the edit.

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
heading from the HHX view inside your existing layout.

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
`build-client.hxml`. That build names the libraries `railshx.client` and
`genes`. They are defined by the `haxe_libraries/*.hxml` files that the
generator wrote, and only [lix](https://github.com/lix-pm/lix.client) reads
those files. With plain Haxe and Haxelib, as installed in this guide, each of
those tasks stops with:

```text
Error: Cannot process [railshx.client]: Library railshx.client is not installed : run 'haxelib install railshx.client'
```

Do not run that `haxelib install` command; no such package is published.

To use those tasks, run Haxe through lix. With lix, the `.haxerc` file that
the generator wrote selects Haxe `4.3.7` and makes `haxe_libraries/` the only
library source. The server build then needs one more file, which the
generator does not write. It points at the package from step 3:

```hxml
# haxe_libraries/reflaxe.ruby.hxml
-cp ${SCOPE_DIR}/.haxelib/reflaxe,ruby/<version with commas, for example 1,27,0>/src/
-D reflaxe.ruby=<version>
```

With that file and the lix `haxe` on the `PATH`, `hxruby:compile` and
`hxruby:compile:client` both passed in the trial app. This part was tested on
one machine that already had the client dependency `helder.set` in its lix
cache. On a new machine, `lix download` fetches it.

The browser does not load the compiled module until you wire it in. The
generator's versions of the files that it did not replace contain these
lines. This guide did not test them in a browser:

```ruby
# config/importmap.rb
pin "railshx/app", to: "railshx/app.js"
pin_all_from "app/javascript/railshx", under: "railshx"
```

```js
// app/javascript/application.js
import "railshx/app"
```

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
  a typed Haxe model from `db/schema.rb`. That Haxe class emits
  `app/models/post.rb`. If your app has that file, the compile stops with the
  ownership error from step 5, and you decide: keep the Ruby model and leave
  the Haxe model out of the build, or move the model to Haxe with
  `-D railshx_force_output_ownership`. There is no checked contract today
  that types an existing model and leaves its Ruby file in place.
- **Migrations, tests, assets, and boot.** Rails runs them. The `hxruby:*`
  tasks compile first and then call the Rails task.

[Gradual Adoption](railshx-gradual-adoption.md) covers each boundary, and
[`examples/rails_interop_app`](../examples/rails_interop_app) is a small app
that uses all of them.

Do not edit a generated file. Change the Haxe source and compile again. Do
not run `hxruby:clean` to tidy up. It removes every file that the manifest
lists. In the trial app that included `build.hxml`, `.haxerc`, `AGENTS.md`,
and the unedited starter sources, as well as the compiled output.

## When Something Fails

| What you see | What to do |
| --- | --- |
| `Refusing to overwrite non-RailsHx-owned file ...` from a generator | Expected for a file that you own. See step 4. |
| `RailsHx refuses to overwrite non-owned Rails artifact ...` from the compile | A Haxe class emits a path that your app has. See step 5. |
| `manifest output checksum drifted` or `manifest output is missing` for a `.hx` file | See step 7a. |
| `expected file app/lib/railshx/generated/main.rb to define constant Railshx::Generated::Main` | See step 7b. |
| `Library railshx.client is not installed` | See [Client JavaScript And `hxruby:dev`](#client-javascript-and-hxrubydev). |
| `Library reflaxe.ruby is not installed`, or the compile stops with no message and status 244 | The `haxe` on your `PATH` does not see the package from step 3. Run `haxelib list` in the application root. If `haxe` is the lix shim, see the same section. |
| Many `warning: already initialized constant HXRuby::...` lines from a `bin/rails` or `rake` command | Noise from two copies of the runtime helpers. The command still works. |
| A Haxe compile error with a file, a line, and a character range | Correct the first error, in the Haxe source. [Working With Coding Agents](agent-workflow.md#how-to-read-a-diagnostic) explains the format and the common slips. |
| A Rails error or backtrace in a generated `.rb` or `.erb` file | Find the Haxe owner of that file and correct it there. See [Debugging Generated Applications](debugging.md). |

`bundle exec rake hxruby:doctor` is the first command to run when the setup
looks wrong. It changes nothing.

## Next Steps

- [Typed Views And HHX](railshx-typed-views.md): tags, locals, partials, and
  forms.
- [Controller Guide](railshx-controller-guide.md): params, redirects, and
  lifecycle hooks.
- [Generator Workflows](railshx-generator-workflows.md): every `hxruby:*`
  generator and task.
- [Working With Coding Agents](agent-workflow.md): the edit-check-fix loop.
  The generated `AGENTS.md` gives the same rules to an agent in your app.

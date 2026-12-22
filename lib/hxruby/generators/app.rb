# frozen_string_literal: true

require "optparse"
require_relative "../version"
require_relative "common"

module HXRuby
  module Generators
    class App
      include Common

      DEFAULTS = {
        output: ".",
        name: "RailsHxApp",
        source: "src_haxe",
        main: "Main",
        rails_output_root: "app/haxe_gen",
        routes: "auto",
        force: false,
      }.freeze

      # The marker comment above the pins that the install adds to a
      # Rails-owned `config/importmap.rb`.
      IMPORTMAP_MARKER = "# RailsHx client modules (added by hxruby:install)."
      IMPORTMAP_PINS = [
        ['pin "railshx/app", to: "railshx/app.js"', %r{^\s*pin\s+["']railshx/app["']}],
        ['pin_all_from "app/javascript/railshx", under: "railshx"', %r{^\s*pin_all_from\s+["']app/javascript/railshx["']}],
      ].freeze

      # Zeitwerk wiring for the Rails-native layout. The legacy layout gets
      # `config/initializers/hxruby_autoload.rb` from the compiler instead.
      AUTOLOAD_INITIALIZER_PATH = "config/initializers/railshx_autoload.rb"

      # Where the agent rules go when the app keeps its own `AGENTS.md`.
      KEPT_AGENTS_RULES_PATH = "docs/railshx/agent_rules.md"

      # The same text documents `--force` for the Rails generator and for the
      # repository script.
      FORCE_HELP = "Replace existing RailsHx scaffold files (build.hxml, build-client.hxml, .haxerc, " \
        "haxe_libraries, the starter Haxe sources, docs/railshx, bin/railshx-*, Procfile.railshx.dev, " \
        "lib/tasks/hxruby.rake, config/initializers/railshx_autoload.rb), also hand-written or edited ones. " \
        "Never replaces a Rails-owned AGENTS.md, CLAUDE.md, application.js, application.css, or config/importmap.rb."

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = DEFAULTS.dup
        OptionParser.new do |parser|
          parser.on("--output PATH") { |value| options[:output] = value }
          parser.on("--name NAME") { |value| options[:name] = value }
          parser.on("--source PATH") { |value| options[:source] = value }
          parser.on("--main CLASS") { |value| options[:main] = value }
          parser.on("--rails-output-root PATH") { |value| options[:rails_output_root] = value }
          parser.on("--routes MODE", "Route mode: auto, haxe, snippet, rails, or none") { |value| options[:routes] = value }
          parser.on("--force", FORCE_HELP) { options[:force] = true }
        end.parse!(argv)
        options
      end

      def initialize(options)
        @output_dir = File.expand_path(options.fetch(:output))
        @app_name = options.fetch(:name)
        @source_dir = options.fetch(:source)
        @main_class = options.fetch(:main)
        @rails_output_root = Common.safe_relative_path(options.fetch(:rails_output_root), label: "--rails-output-root")
        @force = options.fetch(:force)
        @notices = []
        @route_mode = resolve_route_mode(validate_route_mode(options.fetch(:routes)))
      end

      # The install has three kinds of file, and each kind has its own rule
      # for a file that already exists:
      #
      # - Scaffold files (`build.hxml`, `.haxerc`, `bin/railshx-dev`, ...) are
      #   RailsHx-owned. An existing file that RailsHx did not write, or that
      #   was changed after RailsHx wrote it, stops the install unless `--force`
      #   is given.
      # - Starter Haxe sources are written one time. After that they are the
      #   user's source: an existing file with other content is kept.
      # - Rails-shared files (`AGENTS.md`, `application.js`, `application.css`,
      #   `config/importmap.rb`) are replaced only while they are the unchanged
      #   file that RailsHx generated. A Rails-owned file is never replaced,
      #   with or without `--force`: see `shared_action`.
      #
      # `preflight!` checks every scaffold file before the first write, so a
      # refusal leaves the app as it was.
      def run
        @agents_action = shared_action("AGENTS.md")
        @layout_owner = layout_owner
        plan = build_plan
        preflight!(plan)
        plan.each { |step| apply(step) }
        write_claude_import

        puts "[rails:app] Generated RailsHx app files in #{@output_dir}"
        @notices.each { |notice| puts "[rails:app] #{notice}" }
        puts "[rails:app] Next:"
        puts "  bundle exec rake hxruby:start"
        puts "  bin/railshx-dev"
        puts "  bundle exec rake hxruby:dev"
        puts "  bundle exec rake hxruby:doctor"
        puts "  bundle exec rake hxruby:check"
        puts "  bundle exec rake hxruby:clean"
        puts "  bundle exec rake hxruby:gen:routes"
        puts "  bin/railshx-prod"
      end

      private

      def validate_route_mode(value)
        mode = value.to_s
        return mode if %w[auto haxe snippet rails none].include?(mode)

        raise Error, "Invalid --routes #{value.inspect}. Expected auto, haxe, snippet, rails, or none."
      end

      # `auto` keeps the route owner that the app already has. A Haxe route
      # source emits `config/routes.rb`, and the compiler refuses to replace a
      # Rails-owned file. So an app that has its own `config/routes.rb` keeps
      # Rails-owned routes, and a new skeleton gets Haxe-owned routes.
      def resolve_route_mode(mode)
        rails_owned = rails_owned?("config/routes.rb")
        if mode == "auto"
          return "haxe" unless rails_owned

          @notices << "config/routes.rb stays Rails-owned (--routes rails). Add a route such as `get \"railshx\", to: \"home#index\"` to it, then run `bundle exec rake hxruby:gen:routes`."
          return "rails"
        end
        if mode == "haxe" && rails_owned
          @notices << "WARNING: --routes haxe adds a Haxe route source that emits config/routes.rb, and that file is Rails-owned. The compile refuses to replace it. Use --routes rails to keep the Rails routes."
        end
        mode
      end

      Step = Struct.new(:kind, :path, :content, :executable, :header)

      def build_plan
        plan = []
        scaffold = ->(path, content, executable: false, header: false) { plan << Step.new(:scaffold, path, content, executable, header) }
        starter = ->(path, content) { plan << Step.new(:starter, path, content, false, false) }
        shared = ->(path, content) { plan << Step.new(:shared, path, content, false, false) }

        scaffold.call("build.hxml", render_build)
        scaffold.call("build-client.hxml", render_client_build)
        scaffold.call(".haxerc", render_haxerc)
        shared.call("AGENTS.md", render_agents)
        scaffold.call(KEPT_AGENTS_RULES_PATH, render_agents) if @agents_action == :keep
        scaffold.call("haxe_libraries/reflaxe.ruby.hxml", render_reflaxe_ruby_hxml)
        scaffold.call("haxe_libraries/railshx.client.hxml", render_railshx_client_hxml)
        scaffold.call("haxe_libraries/genes.hxml", render_genes_hxml)
        scaffold.call("haxe_libraries/helder.set.hxml", render_helder_set_hxml)
        starter.call(File.join(@source_dir, "#{@main_class}.hx"), render_main)
        starter.call(File.join(@source_dir, "client", "Boot.hx"), render_client_boot)
        starter.call(File.join(@source_dir, "controllers", "HomeController.hx"), render_home_controller)
        starter.call(File.join(@source_dir, "views", "ApplicationLayoutView.hx"), render_application_layout_view) if @layout_owner == :haxe
        starter.call(File.join(@source_dir, "views", "HomeIndexView.hx"), render_home_index_view)
        case @route_mode
        when "haxe"
          starter.call(File.join(@source_dir, "routes", "AppRoutes.hx"), render_app_routes)
          starter.call(File.join(@source_dir, "routes", "Routes.hx"), render_routes)
        when "rails"
          starter.call(File.join(@source_dir, "routes", "Routes.hx"), render_routes)
        when "snippet"
          starter.call(File.join(@source_dir, "routes", "Routes.hx"), render_routes)
          scaffold.call("docs/railshx/routes.md", render_routes_snippet)
        when "none"
          # Deliberately leave route source/helper files alone. This is useful
          # for apps that already have a separate route ownership policy.
        end
        scaffold.call("docs/railshx/gem_layers.md", render_gem_layers_doc)
        scaffold.call("docs/railshx/hotwire.md", render_hotwire_doc)
        shared.call("app/javascript/application.js", render_application_js)
        shared.call("app/assets/stylesheets/application.css", render_application_css)
        shared.call("config/importmap.rb", render_importmap)
        scaffold.call(AUTOLOAD_INITIALIZER_PATH, render_autoload_initializer, header: true) if native_layout?
        scaffold.call("lib/tasks/hxruby.rake", render_rake_task)
        scaffold.call("Procfile.railshx.dev", render_procfile)
        scaffold.call("bin/railshx-dev", render_dev_runner, executable: true)
        scaffold.call("bin/railshx-prod", render_prod_runner, executable: true)
        plan
      end

      # Runs before the first write. It collects every file that the install
      # would refuse, so one error names them all and nothing is
      # half-installed. Only scaffold files can refuse on ownership. A
      # Rails-shared file is skipped here: `shared_action` keeps anything that
      # is not a plain RailsHx-generated file, symlinks included.
      def preflight!(plan)
        manifest = Common.read_manifest(@output_dir)
        conflicts = []
        plan.each do |step|
          next if step.kind == :shared

          path = File.join(@output_dir, step.path)
          begin
            Common.assert_canonical_inside_root!(path, @output_dir, reject_leaf_symlink: true)
          rescue Error => error
            conflicts << error.message
            next
          end
          next unless step.kind == :scaffold
          next if @force || !File.exist?(path)

          entry = Common.manifest_entry(manifest, @output_dir, path)
          if entry && !Common.manifest_checksum_matches?(entry, path)
            conflicts << "Refusing to overwrite modified RailsHx output #{path}."
          elsif !entry && !Common.generated_header?(path)
            conflicts << "Refusing to overwrite non-RailsHx-owned file #{path}."
          end
        end
        return if conflicts.empty?

        raise Error, [
          "RailsHx install stopped before it wrote a file. #{conflicts.length} existing path(s) are in the way:",
          *conflicts.map { |conflict| "  #{conflict}" },
          "Move each file aside, or re-run with --force to replace RailsHx scaffold files. --force never replaces a Rails-owned file such as app/javascript/application.js.",
        ].join("\n")
      end

      def apply(step)
        case step.kind
        when :scaffold
          write(step.path, step.content, executable: step.executable, header: step.header)
        when :starter
          apply_starter(step)
        when :shared
          apply_shared(step)
        end
      end

      # A starter source is a first draft that the user is expected to change,
      # and `hxruby:gen:routes` rewrites `Routes.hx`. A second install must not
      # put the first draft back, so an existing file with other content stays
      # unless `--force` is given.
      def apply_starter(step)
        path = File.join(@output_dir, step.path)
        if File.exist?(path) && !@force
          @notices << "Kept the existing #{step.path}." unless File.file?(path) && File.read(path) == step.content
          return
        end
        write(step.path, step.content, force: true)
      end

      def apply_shared(step)
        action = step.path == "AGENTS.md" ? @agents_action : shared_action(step.path)
        return write(step.path, step.content, force: true) if action == :write

        case step.path
        when "AGENTS.md"
          @notices << "Kept the existing AGENTS.md. The RailsHx agent rules are in #{KEPT_AGENTS_RULES_PATH}: add a line to AGENTS.md that tells agents to read that file."
        when "config/importmap.rb"
          merge_importmap(action)
        when "app/javascript/application.js"
          note_application_js(action)
        when "app/assets/stylesheets/application.css"
          @notices << "Kept the existing app/assets/stylesheets/application.css. The starter styles for `.railshx-home` and `.railshx-card` were not installed." if action == :keep
        end
      end

      # Decides what to do with a file that Rails or the user can own.
      #
      # - `:write`: the file is missing in a new skeleton, or it is the
      #   unchanged file that RailsHx generated. `--force` also replaces a
      #   RailsHx-generated file that was changed later.
      # - `:keep`: the file exists and RailsHx does not own it, or the user
      #   changed the generated file. It is not replaced.
      # - `:absent`: the file is missing in an existing Rails app. The app has
      #   chosen not to have it (for example an app without importmap-rails),
      #   so the install does not create it. `AGENTS.md` is not a Rails file
      #   and is always created when it is missing.
      def shared_action(relative_path)
        path = File.join(@output_dir, relative_path)
        unless File.exist?(path) || File.symlink?(path)
          return relative_path != "AGENTS.md" && existing_rails_app? ? :absent : :write
        end
        return :keep unless File.file?(path) && !File.symlink?(path)

        entry = Common.manifest_entry(Common.read_manifest(@output_dir), @output_dir, path)
        return :keep unless entry

        @force || Common.manifest_checksum_matches?(entry, path) ? :write : :keep
      end

      def existing_rails_app?
        File.file?(File.join(@output_dir, "config", "application.rb"))
      end

      # True when the file exists and RailsHx did not write it.
      def rails_owned?(relative_path)
        path = File.join(@output_dir, relative_path)
        return false unless File.exist?(path) || File.symlink?(path)

        !(Common.generated_header?(path) || Common.manifest_entry(Common.read_manifest(@output_dir), @output_dir, path))
      end

      # The starter Haxe layout emits `app/views/layouts/application.html.erb`.
      # When the app already has that file as a Rails-owned layout, the
      # compiler would refuse to replace it. The starter controller then
      # renders inside the existing layout and no Haxe layout is written.
      def layout_owner
        return :haxe unless rails_owned?("app/views/layouts/application.html.erb")

        @notices << "Kept the Rails-owned app/views/layouts/application.html.erb. The starter controller renders inside it, and no Haxe layout was written."
        :rails
      end

      def native_layout?
        @rails_output_root == DEFAULTS.fetch(:rails_output_root)
      end

      # Adds the two client pins to a Rails-owned `config/importmap.rb`, as
      # `turbo:install` and `stimulus:install` do with this file. Each pin is
      # added only when the file does not have it, so a second run adds
      # nothing. The pins are safe before the first client build:
      # importmap-rails skips a pin whose asset is missing.
      def merge_importmap(action)
        relative_path = "config/importmap.rb"
        if action == :absent
          @notices << "#{relative_path} was not found, so this app does not use importmap-rails. RailsHx did not create it. Load app/javascript/railshx/app.js with the app's own JavaScript setup."
          return
        end

        path = File.join(@output_dir, relative_path)
        content = File.file?(path) ? File.read(path) : nil
        missing = IMPORTMAP_PINS.reject { |_line, pattern| content&.match?(pattern) }.map(&:first)
        return if missing.empty?

        # A symlink or a path that leaves the app is not written through.
        if content.nil? || File.symlink?(path) || !inside_app?(path)
          @notices << "Kept the existing #{relative_path}. Add these lines to it: #{missing.join(" ; ")}"
          return
        end

        addition = +""
        addition << "\n" unless content.empty? || content.end_with?("\n")
        addition << "\n#{IMPORTMAP_MARKER}\n" unless content.include?(IMPORTMAP_MARKER)
        addition << missing.join("\n") << "\n"
        File.write(path, content + addition)
        @notices << "Added the RailsHx client pins to #{relative_path}. The rest of the file is unchanged."
      end

      def inside_app?(path)
        Common.assert_canonical_inside_root!(path, @output_dir, reject_leaf_symlink: true)
        true
      rescue Error
        false
      end

      # The install does not add the import to a Rails-owned `application.js`.
      # A static import of a module that does not exist stops the whole
      # entrypoint in the browser, Turbo included, and the module exists only
      # after the first client build.
      def note_application_js(action)
        relative_path = "app/javascript/application.js"
        if action == :absent
          @notices << "#{relative_path} was not found. RailsHx did not create it. Import app/javascript/railshx/app.js from the app's own JavaScript entrypoint."
          return
        end
        path = File.join(@output_dir, relative_path)
        return if File.file?(path) && File.read(path).match?(%r{^\s*import\s+["']railshx/app["']})

        @notices << "Kept the existing #{relative_path}. After `bundle exec rake hxruby:compile:client` writes app/javascript/railshx/app.js, add this line to load the Haxe client: import \"railshx/app\""
      end

      def write(relative_path, content, executable: false, header: false, force: @force)
        Common.write_file(
          File.join(@output_dir, relative_path),
          content,
          force: force,
          executable: executable,
          root: @output_dir,
          kind: generator_kind(relative_path),
          source: "hxruby:install",
          header: header
        )
      end

      # Claude Code reads `CLAUDE.md`, not `AGENTS.md`, so the app gets a small
      # `CLAUDE.md` that imports the generated `AGENTS.md`.
      #
      # Many apps already keep a hand-written `CLAUDE.md`. That file is the
      # user's own agent configuration, so this writer is stricter than
      # `Common.write_file`: it writes only when the file is missing or is the
      # unchanged file that RailsHx generated (manifest entry with a matching
      # checksum). Any other file is kept as it is, with or without `--force`,
      # and the install continues. The user gets one line that says how to
      # import `AGENTS.md` by hand.
      def write_claude_import
        relative_path = "CLAUDE.md"
        path = File.join(@output_dir, relative_path)
        if File.exist?(path) || File.symlink?(path)
          entry = Common.manifest_entry(Common.read_manifest(@output_dir), @output_dir, path)
          unless entry && File.file?(path) && !File.symlink?(path) && Common.manifest_checksum_matches?(entry, path)
            puts "[rails:app] Kept the existing #{relative_path}. Add the line `@AGENTS.md` to it so that Claude Code reads the RailsHx rules."
            return
          end
        end
        write(relative_path, render_claude)
      end

      def generator_kind(relative_path)
        case relative_path
        when /\A#{Regexp.escape(@source_dir)}\//
          "haxe_source"
        when /\Ahaxe_libraries\//
          "haxe_dependency"
        when ".haxerc"
          "haxe_config"
        when /\Aapp\/javascript\//
          "client_js"
        when /\Aapp\/assets\//
          "asset"
        when /\Aconfig\//
          "rails_config"
        when /\Adocs\//
          "docs"
        when /\Alib\/tasks\//
          "rake_task"
        when /\Abin\//
          "bin_script"
        else
          "app_scaffold"
        end
      end

      # The `include("test_haxe")` line compiles every Haxe-authored Rails test
      # under `test_haxe/` (the default directory of `hxruby:test`,
      # `hxruby:mailer`, and `hxruby:scaffold`). No app class refers to a test
      # class, so without this line Haxe never types a new test: the compile
      # passes, `test/generated/**` gets no file, and `bin/rails test` runs
      # nothing for it. Haxe resolves the package from the app root, which is
      # always on its class path, and skips the line while the directory does
      # not exist.
      def render_build
        [
          "-lib reflaxe.ruby",
          "-D ruby_output=.",
          "-D reflaxe_runtime",
          "-D reflaxe_ruby_rails",
          @rails_output_root == "app/haxe_gen" ? nil : "-D reflaxe_ruby_rails_output_root=#{@rails_output_root}",
          "-cp #{@source_dir}",
          "--macro reflaxe.ruby.CompilerBootstrap.Start()",
          "--macro reflaxe.ruby.CompilerInit.Start()",
          "# Compile the Haxe-authored Rails tests in test_haxe/ (bin/rails generate hxruby:test).",
          "# Without this line a test that Main does not import is never compiled or run.",
          "--macro include(\"test_haxe\")",
          "-main #{@main_class}",
          "",
        ].compact.join("\n")
      end

      def render_client_build
        [
          "-cp #{@source_dir}",
          "-lib railshx.client",
          "# HXRUBY_GEM_ROOT is set by the generated rake tasks so client code can",
          "# resolve the installed RailsHx client helpers and vendored Genes source.",
          "# Genes emits split ES modules that Rails can serve through importmap/Propshaft.",
          "# The generated haxe_libraries/*.hxml files point at the packaged hxruby root.",
          "-lib genes",
          "-D js-es=6",
          "--macro genes.Generator.use()",
          "--macro addMetadata('@:genes.disableNativeAccessors', 'haxe.Exception')",
          "-main client.Boot",
          "-js app/javascript/railshx/app.js",
          "# Write a source map beside each module. Genes reads js-source-map, not the",
          "# generic source-map define. Rails does not serve the .hx files, so each map",
          "# also embeds its Haxe source text for browser developer tools.",
          "-D js-source-map",
          "-D source-map-content",
          "-D js-unflatten",
          "--dce=full",
          "",
        ].join("\n")
      end

      def render_haxerc
        [
          "{",
          '  "version": "4.3.7",',
          '  "resolveLibs": "scoped"',
          "}",
          "",
        ].join("\n")
      end

      # Documentation links in generated files point at the tag of the
      # installed gem, so the linked text matches the installed behaviour. The
      # `0.0.0` development version has no tag; it links to `main`.
      def upstream_doc_url(doc_path)
        ref = HXRuby::VERSION == "0.0.0" ? "main" : "v#{HXRuby::VERSION}"
        "https://github.com/fullofcaffeine/reflaxe.ruby/blob/#{ref}/docs/#{doc_path}"
      end

      # With the default Rails-native layout, generated Ruby goes to the
      # ordinary Rails paths. A custom `--rails-output-root` selects the legacy
      # layout, which writes generated Ruby under that root.
      def generated_ruby_locations
        if @rails_output_root == DEFAULTS.fetch(:rails_output_root)
          "generated Ruby in `app/models`, `app/controllers`, and the other Rails paths, generated support code in `app/lib/railshx/generated/**`"
        else
          "generated Ruby in `#{@rails_output_root}/**`"
        end
      end

      def render_claude
        [
          "@AGENTS.md",
          # The app kept its own AGENTS.md, so the RailsHx rules are in a second file.
          @agents_action == :keep ? "@#{KEPT_AGENTS_RULES_PATH}" : nil,
          "",
          "## Claude Code notes",
          "",
          "- `#{@agents_action == :keep ? KEPT_AGENTS_RULES_PATH : "AGENTS.md"}` (imported above) has the RailsHx rules for this app. Claude Code does not load nested `AGENTS.md` files automatically: if a subdirectory has one, read it before you change files there.",
          "- After each Haxe or HHX edit, run `bundle exec rake hxruby:check`. Fix the first error in the Haxe source, not in generated Ruby, ERB, or JavaScript.",
          "- Add your own Claude-specific notes below. RailsHx does not overwrite this file after you change it.",
          "",
        ].compact.join("\n")
      end

      def render_agents
        [
          "# RailsHx App Agent Instructions",
          "",
          "This Rails app uses RailsHx: Haxe/HHX is the typed source for generated Ruby, ERB, routes, migrations, and client JavaScript where this app has explicitly chosen Haxe ownership. Rails still owns runtime tasks such as `bin/rails db:migrate`, `bin/rails test`, Zeitwerk, ActionCable, Turbo, and assets.",
          "",
          "## Development Loop",
          "",
          "- Prefer `bundle exec rake hxruby:start` for a one-command compile-and-run loop.",
          "- Prefer `bin/railshx-dev` (or `bundle exec rake hxruby:dev`) while editing Haxe/HHX/Haxe JS. It builds server/client once, starts Rails, debounces edit bursts, and rebuilds only affected HXML targets. `hxruby:start:watch` remains a compatibility alias.",
          "- The watcher compiles the server and client targets side by side, each through its own managed Haxe compile server (`haxe --wait`). When a compile ends, it prints the compiler output, a `[hxruby] hint:` line for each known Rails mistake, and one result line, such as `[hxruby] rebuilt the server target in 812 ms (server)` or `[hxruby:watch] client rebuild failed: ...`. If the server has a problem the rebuild runs as a direct compile and the line ends with `(direct: <reason>)`. Set `HXRUBY_NO_SERVER=1` to keep every rebuild direct. The server state is in `tmp/hxruby/`; one-shot tasks such as `hxruby:compile` and `hxruby:check` never use the server.",
          "- Use `bundle exec rake hxruby:doctor` for non-mutating Haxe/build-file/manifest/output-root diagnostics while onboarding or debugging.",
          "- Use `bundle exec rake hxruby:check` for a fast compile plus generated Ruby `ruby -c` gate; add `CLIENT=1`, `ROUTES=1`, or `ZEITWERK=1` when that lane should cover more RailsHx/Rails seams.",
          "- Use `bundle exec rake hxruby:clean` only when you want to remove compiled RailsHx output (generated Ruby, ERB, migrations, and routes). It keeps the Haxe sources, `.hxml` files, `.haxerc`, and guidance files that a generator wrote, and it does not delete Rails-owned files. `DRY_RUN=1` lists the files first.",
          "- Prefer `bundle exec rake hxruby:db:migrate`, `bundle exec rake hxruby:db:prepare`, and `bundle exec rake hxruby:test` when Rails should consume generated artifacts; these wrappers compile first, then delegate to ordinary Rails.",
          "- Use `bundle exec rake hxruby:gen:template PATH=... LOCALS=...` for focused Haxe-owned HHX views/partials and `bundle exec rake hxruby:gen:test NAME=... TYPE=model|request` when a Rails test benefits from typed Haxe contracts. Vanilla Rails tests/templates remain valid for Rails-owned/adoption seams.",
          "- Use `bundle exec rake hxruby:rails TASK=zeitwerk:check` for less common Rails tasks that should run after Haxe-owned artifacts are refreshed.",
          "- Run `bundle exec rake hxruby:compile`, `bundle exec rake hxruby:compile:client`, `bundle exec rake hxruby:gen:routes`, and Rails tests before landing changes that affect generated artifacts.",
          "- Generated Rails files are build output unless they are explicitly Rails-owned adoption files. Do not hand-edit #{generated_ruby_locations}, generated HHX ERB in `app/views/**`, generated importmap client modules in `app/javascript/railshx/**`, or RailsHx-owned migration artifacts.",
          "- For server failures, use the generated Ruby or ERB path and line from the Ruby/Rails backtrace as the supported line-level debugging source. Use `.railshx/manifest.json` and generated headers to confirm ownership, then fix the owning Haxe/HHX and regenerate.",
          "- The client build writes a source map beside each module in `app/javascript/railshx/**`, so browser developer tools show the Haxe source. Server-side Ruby does not map backtrace lines to Haxe/HHX, so keep Ruby/Rails debugging knowledge in the loop.",
          "",
          "## Reading A Compile Error",
          "",
          "- A compile error has this shape: `#{@source_dir}/controllers/HomeController.hx:12: characters 5-20 : message`. The parts are the Haxe file, the line, the character range on that line, and the message.",
          "- For data in place of text, run `bundle exec rake hxruby:check FORMAT=json`. Standard output is then one JSON line: `ok`, and `diagnostics` with `severity`, `file`, `line`, `column`, `endLine`, `endColumn`, `message`, `code` and `hint` for each entry. The usual text goes to the error stream. A `code` such as `RHX3001` is stable; match on it, not on the message text. The codes are in #{upstream_doc_url("diagnostic-codes.md")}",
          "- Fix the first line that has this shape. Later errors are often effects of the first one.",
          "- The file in the message is always Haxe or HHX source. Fix that file, then run `bundle exec rake hxruby:check` again.",
          "- Ignore a trailing `Build failure` line. After an HHX markup error it points into `RailsInlineMarkup.hx`; the line before it has your file and the real message.",
          "- A typo in a `where` or `create` argument prints several lines about overloads. Find the line that names the problem, such as `has extra field isCompletd`.",
          "- Add `-D message.reporting=pretty` to `build.hxml` to print the source line with a marker under the failing range. This format is easier for a person. The default one-line format is easier to parse.",
          "- The full guide is #{upstream_doc_url("agent-workflow.md")}",
          "",
          "## Common Slips",
          "",
          "- Do not edit generated Ruby, ERB, or JavaScript. The next compile overwrites it. The generated header or `.railshx/manifest.json` shows that RailsHx owns a file; change the Haxe class in `#{@source_dir}/**` that owns it. A file with no generated header and no manifest entry is Rails-owned: edit it directly.",
          "- A stale route helper, such as `Class<routes.Routes> has no field missingPath`, means that the route externs are old. Add the route, then run `bundle exec rake hxruby:gen:routes` (or `bundle exec rake hxruby:check ROUTES=1`).",
          "- Template locals come from the view. `Template.of(HomeIndexView)` carries the locals type that the view declares, so pass exactly those locals. Do not add a `Template<...>` type ascription; remove an old one instead of editing it.",
          "- DSLs must be valid Haxe. Use `static final routes = { ... }`, `static final lifecycle = { ... }`, and HHX markup. Ruby class-body calls, `nil`, `unless`, and statement modifiers do not parse.",
          "- An HHX view method must be one `return` of markup. Pass computed values as typed locals or move them to a static view helper.",
          "- Haxe members use camelCase (`userId`, `todosPath`). The compiler emits the Ruby names (`user_id`, `todos_path`).",
          "- String interpolation needs single quotes: `'Hello ${name}'`.",
          "",
          "## Escape Hatches To Avoid",
          "",
          "Each of these turns a compile-time check off. Do not use them to make the types fit. If one is really necessary, add a comment that gives the reason, and ask a person to review it.",
          "",
          "- `Template.external(\"path\")` skips the check that the template file exists. Use `Template.of(ViewClass)` for HHX views and `Template.existing(\"path\")` for Rails-owned ERB.",
          "- `SafeUrl.unchecked(value)` skips the URL scheme check. Use a route helper or `SafeUrl.checked(value)`.",
          "- `@:railsAllowRawErb` permits raw ERB strings in a RailsHx-owned view. Use HHX tags, and keep raw ERB only in Rails-owned files.",
          "- Raw SQL strings such as `Todo.where(\"is_completed = 0\")` do not compile in the canonical query API. Use typed fields and values, such as `Todo.where({isCompleted: false})` and `Todo.f.title.asc()`.",
          "- `Dynamic` removes all type checks on a value. Use a typedef, an enum, an extern, or a typed facade.",
          "- `cast` removes the type check at one expression. Correct the type, or add a typed conversion.",
          "- `untyped __ruby__(...)` injects raw Ruby that the compiler cannot check. Use a typed `ruby.*` or `rails.*` facade, or declare an extern for the Ruby API.",
          "- Other names that contain `unchecked`, `external`, or `raw` have the same purpose. The full list is #{upstream_doc_url("railshx-escape-hatch-security-audit.md")}",
          "",
          "## RailsHx Authoring Rules",
          "",
          "- Author RailsHx-owned templates as typed HHX, not raw ERB strings. Existing Rails-owned ERB may be consumed through typed adoption contracts.",
          "- Target-shaped Haxe APIs are valid when intentional and useful for migration, interop, Rails predictability, or familiar framework mental models. They should still be typed/toolable and should leverage Haxe's types, macros, generated refs, properties, completion, and compile-time diagnostics where practical.",
          "- Prefer typed refs over strings: route helpers, model fields, params keys, template refs, Turbo stream names/targets, DOM hooks, and generated selectors should come from Haxe constants/macros where available.",
          "- Prefer intent-first RailsHx APIs over mechanical Ruby-object mirrors in app code. Low-level typed stores/facades may exist, but controllers should use semantic/property-style surfaces such as `this.flash.notice(\"Saved\")`, `this.flash.alert(\"Admins only\")`, `request.format().json()`, and `response.status()` when available, while RailsHx still emits ordinary Rails output. Target-shaped Haxe is valid when intentional and useful at an interop boundary, not as accidental syntax copying.",
          "- Keep generated Ruby/Rails output recognizable to Rails developers: ordinary controllers, models, migrations, route helpers, templates, Turbo Streams, ActionCable, and tests.",
          "- If a classic Rails/Hotwire app would not need custom JavaScript, timers, manual fetches, post-render repair hooks, or duplicate client-side templates for a behavior, RailsHx should not need them either. Add or improve the typed RailsHx wrapper around the Rails primitive instead.",
          "- For realtime DOM updates, prefer the normal Hotwire shape: render current state on page load, subscribe with typed HHX such as `<turbo_stream_from stream=${...} />`, and broadcast server-rendered typed partials through `TurboStreams.broadcast*To(...)`. Use Haxe JS `MyChannel.client.subscribe(...)` only for custom non-DOM protocols or genuinely client-owned behavior; reserve `Consumer.subscribeExternal(...)` for Rails-owned channels without a Haxe contract.",
          "- Do not duplicate the same UI in HHX and Haxe JS string/DOM builders. If Rails can render the row/panel partial, broadcast or render that partial.",
          "",
          "## Scope Rule",
          "",
          "- Put future agent guidance in the narrowest inherited `AGENTS.md`: app-specific RailsHx workflow here, upstream compiler/framework rules in the `reflaxe.ruby` repo, and library-specific client/compiler guidance in the relevant dependency docs.",
          "",
        ].join("\n")
      end

      # For lix only. The `.haxerc` above makes `haxe_libraries/` the one
      # library source of the lix `haxe` command, so `-lib reflaxe.ruby` needs
      # a file here. The file points at the package that `haxelib install` put
      # in the `.haxelib/` directory of the app; Haxelib writes each `.` of a
      # name or a version as `,` in that path. Plain Haxe does not read this
      # file: it asks Haxelib.
      def render_reflaxe_ruby_hxml
        [
          "# For lix. Plain Haxe finds reflaxe.ruby through Haxelib and does not read this file.",
          "# The path is the package that these commands install in the application root:",
          "#   haxelib newrepo",
          "#   haxelib install ./reflaxe.ruby-#{HXRuby::VERSION}.zip --skip-dependencies",
          "# After you install another version, run `bin/rails generate hxruby:install` again.",
          "-cp ${SCOPE_DIR}/.haxelib/reflaxe,ruby/#{HXRuby::VERSION.tr('.', ',')}/src/",
          "-D reflaxe.ruby=#{HXRuby::VERSION}",
          "--macro reflaxe.ruby.CompilerBootstrap.Start()",
          "--macro reflaxe.ruby.CompilerInit.Start()",
          "",
        ].join("\n")
      end

      def render_genes_hxml
        [
          "# RailsHx vendors Genes so generated apps get readable ES module output",
          "# without adding a second JavaScript bundler. `hxruby` rake tasks set",
          "# HXRUBY_GEM_ROOT before invoking Haxe.",
          "-cp ${HXRUBY_GEM_ROOT}/vendor/genes/src",
          "-lib helder.set",
          "-D genes=0.4.14",
          "",
        ].join("\n")
      end

      def render_railshx_client_hxml
        [
          "# RailsHx browser/client helpers are shipped by the hxruby gem.",
          "# This keeps JavaScript builds away from the Ruby target compiler and",
          "# Ruby-only std overrides while preserving shared typed RailsHx tokens.",
          "-cp ${HXRUBY_GEM_ROOT}/std",
          "-D railshx.client=#{HXRuby::VERSION}",
          "--macro rails.macros.HotwireContractMacro.enable()",
          "",
        ].join("\n")
      end

      def render_helder_set_hxml
        [
          '# @install: lix --silent download "haxelib:/helder.set#0.3.1" into helder.set/0.3.1/haxelib',
          "-cp ${HAXE_LIBCACHE}/helder.set/0.3.1/haxelib/src",
          "-D helder.set=0.3.1",
          "",
        ].join("\n")
      end

      def render_main
        haxe_layout = @layout_owner == :haxe
        imports = [
          "import controllers.HomeController;",
          haxe_layout ? "import views.ApplicationLayoutView;" : nil,
          "import views.HomeIndexView;",
        ].compact
        imports << "import routes.AppRoutes;" if @route_mode == "haxe"
        route_lines = if @route_mode == "haxe"
                        [
                          "\t\tvar routes:Class<AppRoutes> = null;",
                        ]
                      else
                        [
                          "\t\t// Routes are #{@route_mode}-owned for this generated app.",
                        ]
                      end
        [
          *imports,
          "",
          "// RailsHx compile sentinel.",
          "//",
          "// The generated app starts with a real typed Rails graph instead of an",
          "// empty Haxe project: a controller and an HHX view, plus a layout and",
          "// routes where Haxe owns them. Keeping these classes referenced here means",
          "// renames fail during Haxe compilation before Rails can receive stale",
          "// generated artifacts. Views and routes compile to ERB and",
          "// config/routes.rb. They have no Ruby constant, so each reference is a",
          "// typed `null` local, not a class value.",
          "class #{@main_class} {",
          "\tstatic function main() {",
          "\t\tvar controller:HomeController = null;",
          haxe_layout ? "\t\tvar layout:Class<ApplicationLayoutView> = null;" : "\t\t// The layout is the Rails-owned app/views/layouts/application.html.erb.",
          "\t\tvar home:Class<HomeIndexView> = null;",
          *route_lines,
          haxe_layout ? "\t\tSys.println(controller == null && layout == null && home == null);" : "\t\tSys.println(controller == null && home == null);",
          "\t}",
          "}",
          "",
        ].compact.join("\n")
      end

      def render_client_boot
        [
          "package client;",
          "",
          "import js.Browser;",
          "import reflaxe.js.Async;",
          "import reflaxe.js.Async.await;",
          "",
          "// Generated RailsHx client entrypoint.",
          "//",
          "// Demonstrates: typed Haxe-authored browser code compiled through Genes",
          "// into Rails importmap-friendly ES modules. `@:async` is read by Genes",
          "// and `await(...)` lowers to native JavaScript `await`, so this remains",
          "// ordinary browser/Turbo code rather than a RailsHx runtime.",
          "class Boot {",
          "\tpublic static function main():Void {",
          "\t\tBrowser.console.log(#{Common.haxe_string("#{@app_name} RailsHx client boot")});",
          "\t\treadySoon();",
          "\t}",
          "",
          "\t@:async",
          "\tstatic function readySoon():Void {",
          "\t\tawait(Async.delay(50));",
          "\t\tBrowser.document.documentElement.setAttribute(\"data-railshx-client\", \"ready\");",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_home_controller
        haxe_layout = @layout_owner == :haxe
        [
          "package controllers;",
          "",
          "import rails.action_view.Template;",
          "import rails.macros.ViewMacro;",
          haxe_layout ? "import views.ApplicationLayoutView;" : nil,
          "import views.HomeIndexView;",
          "",
          "typedef HomeIndexLocals = {",
          "\tvar appName:String;",
          "}",
          "",
          "// Generated RailsHx home controller.",
          "//",
          *(if haxe_layout
              [
                "// Demonstrates: typed ActionController authoring, typed template locals,",
                "// and a typed layout reference. Rails receives normal controller Ruby.",
              ]
            else
              [
                "// Demonstrates: typed ActionController authoring and typed template",
                "// locals. Rails receives normal controller Ruby, and the view renders",
                "// inside the Rails-owned application layout.",
              ]
            end),
          "// Type safety: renaming `HomeIndexView`, changing `HomeIndexLocals`, or",
          "// removing the `index` action breaks Haxe compilation before routes/render",
          "// calls can drift.",
          "@:railsController",
          "class HomeController extends rails.action_controller.Base {",
          "\tstatic final lifecycle = [];",
          "",
          "\tpublic function index():Void {",
          *(if haxe_layout
              [
                "\t\tViewMacro.renderTemplateWithLayout(this, Template.of(HomeIndexView), {",
                "\t\t\tappName: #{Common.haxe_string(@app_name)}",
                "\t\t}, Template.layout(ApplicationLayoutView));",
              ]
            else
              [
                "\t\tViewMacro.renderTemplate(this, Template.of(HomeIndexView), {",
                "\t\t\tappName: #{Common.haxe_string(@app_name)}",
                "\t\t});",
              ]
            end),
          "\t}",
          "}",
          "",
        ].compact.join("\n")
      end

      def render_application_layout_view
        [
          "package views;",
          "",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated RailsHx layout authored as typed HHX.",
          "//",
          "// Demonstrates: Rails layout helpers as Haxe inline markup instead of",
          "// hand-written ERB. The compiler emits `app/views/layouts/application.html.erb`.",
          "@:railsTemplate(\"layouts/application\")",
          "@:railsTemplateAst(\"render\")",
          "class ApplicationLayoutView {",
          "\tpublic static function render():HtmlNode {",
          "\t\treturn <>",
          "\t\t\t<doctype_html />",
          "\t\t\t<html>",
          "\t\t\t\t<head>",
          "\t\t\t\t\t<title>#{@app_name}</title>",
          "\t\t\t\t\t<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\" />",
          "\t\t\t\t\t<csrf_meta_tags />",
          "\t\t\t\t\t<csp_meta_tag />",
          "\t\t\t\t\t<stylesheet_link_tag name=\"application\" data-turbo-track=\"reload\" />",
          "\t\t\t\t\t<javascript_importmap_tags />",
          "\t\t\t\t</head>",
          "\t\t\t\t<body>",
          "\t\t\t\t\t<rails_yield />",
          "\t\t\t\t</body>",
          "\t\t\t</html>",
          "\t\t</>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_home_index_view
        [
          "package views;",
          "",
          "import controllers.HomeController.HomeIndexLocals;",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated RailsHx home page authored as typed HHX.",
          "//",
          "// Demonstrates: inline Rails HHX with typed locals. `locals.appName` is",
          "// checked by Haxe and emitted as normal ERB inside the generated template.",
          "@:railsTemplate(\"controllers/home/index\")",
          "@:railsTemplateAst(\"render\")",
          "class HomeIndexView {",
          "\tpublic static function render(locals:HomeIndexLocals):HtmlNode {",
          "\t\treturn <main class=\"railshx-home\">",
          "\t\t\t<section class=\"railshx-card\">",
          "\t\t\t\t<p class=\"railshx-eyebrow\">RailsHx starter</p>",
          "\t\t\t\t<h1>${locals.appName} is running from typed Haxe.</h1>",
          "\t\t\t\t<p>",
          "\t\t\t\t\tEdit <code>src_haxe/views/HomeIndexView.hx</code>, keep",
          "\t\t\t\t\t<code>bin/railshx-dev</code> running, and refresh Rails.",
          "\t\t\t\t</p>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_app_routes
        [
          "package routes;",
          "",
          "import controllers.HomeController;",
          "import rails.macros.RoutesDsl.*;",
          "",
          "// Haxe-owned Rails routes.",
          "//",
          "// This emits ordinary `config/routes.rb`; route helper externs still come",
          "// from Rails route output via `bundle exec rake hxruby:gen:routes`.",
          "@:railsRoutes",
          "class AppRoutes {",
          "\tstatic final routes = {",
          "\t\troot(to(HomeController, index));",
          "\t};",
          "}",
          "",
        ].join("\n")
      end

      def render_routes
        [
          "package routes;",
          "",
          "// Run `bundle exec rake hxruby:gen:routes` after adding Rails routes.",
          "//",
          "// Demonstrates: the typed route-helper extern that will be regenerated from",
          "// Rails route output.",
          "// Type safety: generated helpers give Haxe compile-time arity checks instead",
          "// of route strings.",
          "// IntelliSense: editors should complete generated route helpers here after",
          "// route sync.",
          "// Ruby/Rails output: direct calls to Rails route helper methods.",
          '@:native("self")',
          "extern class Routes {",
          "\t// Generated route helpers will be written here.",
          "}",
          "",
        ].join("\n")
      end

      def render_routes_snippet
        [
          "# RailsHx Routes Snippet",
          "",
          "This app was generated with `--routes=snippet`, so RailsHx did not",
          "create `#{File.join(@source_dir, "routes", "AppRoutes.hx")}` or mutate",
          "`config/routes.rb`.",
          "",
          "Choose one route source of truth:",
          "",
          "## Haxe-owned",
          "",
          "Create `#{File.join(@source_dir, "routes", "AppRoutes.hx")}`:",
          "",
          "```haxe",
          "package routes;",
          "",
          "import controllers.HomeController;",
          "import rails.macros.RoutesDsl.*;",
          "",
          "@:railsRoutes",
          "class AppRoutes {",
          "\tstatic final routes = {",
          "\t\troot(to(HomeController, index));",
          "\t};",
          "}",
          "```",
          "",
          "Then run:",
          "",
          "```bash",
          "bundle exec rake hxruby:compile",
          "bundle exec rake hxruby:routes MODE=haxe-owned",
          "```",
          "",
          "## Rails-owned",
          "",
          "Add the route to `config/routes.rb` yourself:",
          "",
          "```ruby",
          "Rails.application.routes.draw do",
          "  root \"home#index\"",
          "end",
          "```",
          "",
          "Then run:",
          "",
          "```bash",
          "bundle exec rake hxruby:routes MODE=rails-owned",
          "```",
          "",
        ].join("\n")
      end

      def render_gem_layers_doc
        [
          "# RailsHx Gem Layers",
          "",
          "Use this file as the app-local template for wrapping installed Ruby/Rails gems with typed Haxe contracts.",
          "",
          "Rails and Bundler still own gem installation and runtime behavior. RailsHx should own only the typed Haxe layer around that gem: externs, mixin/patch contracts, macros, route/helper contracts, tests, and docs.",
          "",
          "## Workflow",
          "",
          "1. Install and configure the Ruby gem normally.",
          "",
          "   ```bash",
          "   bundle add devise",
          "   bin/rails generate devise:install",
          "   bin/rails generate devise User",
          "   ```",
          "",
          "2. Run a deterministic inventory before asking an LLM for help.",
          "",
          "   ```bash",
          "   bin/rails generate hxruby:adopt --gem devise --discover",
          "   bin/rails generate hxruby:adopt --gem devise --write contracts",
          "   bin/rails generate hxruby:adopt --service RbsPriceFormatter --rbs sig/rbs_price_formatter.rbs",
          "   bin/rails generate hxruby:adopt --service Billing::PriceFormatter --yard app/services/billing/price_formatter.rb",
          "   ```",
          "",
          "   The optional `--rbs` and `--yard` commands are service-specific: the constant must be explicit, the canonical input must stay inside the app root, and only complete positional signatures with supported scalar, nilable, Symbol, or Array types are generated. Missing files, symlink escapes, malformed RBS structure, and unsupported method shapes fail or remain precise review omissions; formal metadata never becomes a broad fallback type. Generic `--gem ... --discover` / `--write contracts` also finds YARD tags automatically under the Bundler-resolved gem `lib` root, canonicalizes every source, rejects symlink escapes, and makes a YARD-backed constant precise-or-omitted across reopened files. Ruby source is never executed.",
          "",
          "   Capture what RailsHx can prove mechanically: gem version/path, public constants, RBS signatures, automatically discovered gem YARD signatures, explicitly selected app-service YARD signatures, source-defined modules/methods, Rails routes, generated migrations, initializers, model concerns, controller helpers, and test helpers.",
          "",
          "3. Emit or maintain a conservative Haxe skeleton under `src_haxe/interop/gems/<gem_name>`.",
          "",
          "   ```haxe",
          "   package interop.gems.devise;",
          "",
          "   // App-local typed contract around Devise. Keep uncertain APIs marked",
          "   // with TODO/review comments instead of pretending they are safe.",
          "   extern class DeviseHelpers {",
          "     public static function authenticateUser(controller:rails.action_controller.Base):Void;",
          "   }",
          "   ```",
          "",
          "4. Ask an LLM only after the deterministic skeleton exists.",
          "",
          "   Give it this file, the generated `docs/railshx/gems/<gem>.md` inventory, the gem docs/source, and the RailsHx docs for extension contracts/gem layers. Ask it for a patch that follows RailsHx patterns, not for unchecked dynamic code.",
          "",
          "   Any capable model can do this step. RailsHx does not generate a prompt file: the inputs above are the prompt, and the compile and test gates in step 5 decide if the patch is accepted.",
          "",
          "   For Devise, read the upstream DeviseHx design before you implement a reusable companion layer.:",
          "   #{upstream_doc_url("railshx-devisehx-design.md")}",
          "",
          "5. Validate the result.",
          "",
          "   ```bash",
          "   bundle exec rake hxruby:compile",
          "   bundle exec rake hxruby:gen:routes",
          "   bundle exec rake hxruby:test",
          "   ```",
          "",
          "## Rules",
          "",
          "- Deterministic metadata wins over LLM guesses.",
          "- Missing or unsafe gem paths should fail closed.",
          "- Generated Haxe should compile before it is trusted.",
          "- Uncertain APIs should stay review-marked, not silently become `Dynamic`.",
          "- Popular layers such as Devise can graduate into reusable packages like `devisehx` or `hxruby-devise`; app-local contracts are still useful for project-specific policy.",
          "- Keep Devise login/logout/login-as-guest examples in a dedicated DeviseHx example once that companion layer exists; the starter's generic gem-layer flow is dependency-light by default.",
          "",
          "See the upstream RailsHx guide: #{upstream_doc_url("railshx-gem-layers.md")}",
          "",
        ].join("\n")
      end

      def render_hotwire_doc
        [
          "# RailsHx Typed Hotwire Scaffold",
          "",
          "This app already includes the server and `railshx.client` build lanes",
          "needed by generated realtime resources. Generate one explicitly:",
          "",
          "```bash",
          "bin/rails generate hxruby:scaffold Message body:String --controller --hotwire",
          "bundle exec rake hxruby:compile",
          "haxe hotwire-hooks.hxml",
          "```",
          "",
          "`--hotwire` keeps the resource contract in typed Haxe and emits ordinary",
          "Rails/Turbo output. The scaffold includes:",
          "",
          "- a browser-safe `@:hotwireHooks` declaration for stream and selectors;",
          "- a server-only `@:hotwireContract` for stream, target, row template,",
          "  locals mapping, and the create broadcast;",
          "- an HHX index subscription, statically owned DOM target, and row partial;",
          "- a Minitest `ActionCable::TestHelper` broadcast assertion;",
          "- `hotwire-hooks.hxml`, which exports macro-derived selectors for",
          "  Playwright without copying literals.",
          "",
          "The option requires `--controller`. Generated broadcast assertions are",
          "currently Minitest-only; an RSpec app should use `--skip-tests` and add",
          "its own independently verified matcher contract instead of receiving a",
          "guessed translation.",
          "",
          "Rails still owns Turbo Streams, ActionCable, rendering, and test runtime.",
          "RailsHx owns the typed authoring contracts and compile-time drift checks.",
          "",
        ].join("\n")
      end

      def render_rake_task
        [
          "begin",
          '  require "hxruby/tasks"',
          "rescue LoadError => error",
          '  warn "RailsHx tasks unavailable: #{error.message}"',
          '  warn "Add the hxruby gem or run with the repository checkout on RUBYLIB."',
          "end",
          "",
        ].join("\n")
      end

      # Rails autoloads `app/lib`, so without this file Zeitwerk expects
      # `app/lib/railshx/generated/main.rb` to define `Railshx::Generated::Main`.
      # A file in `config/initializers` can still change the main autoloader:
      # Rails sets it up after the initializers have run, and keeps the
      # directories that are already configured.
      def render_autoload_initializer
        [
          "# Zeitwerk wiring for the RailsHx support directories.",
          "#",
          "# The compiler writes support classes such as `Main` to",
          "# `app/lib/railshx/generated`. They are top-level constants, so that",
          "# directory is its own autoload root. `app/lib/railshx/runtime` holds a",
          "# copy of the hxruby helpers and the compiled Haxe std types. Those files",
          "# are loaded with `require` and are not autoloadable.",
          "railshx_generated_root = Rails.root.join(\"app/lib/railshx/generated\")",
          "railshx_runtime_root = Rails.root.join(\"app/lib/railshx/runtime\")",
          "",
          "Rails.autoloaders.main.ignore(railshx_runtime_root)",
          "# Zeitwerk accepts only an existing directory. The directory appears with",
          "# the first compile; restart Rails after that compile.",
          "Rails.autoloaders.main.push_dir(railshx_generated_root) if railshx_generated_root.directory?",
          "",
        ].join("\n")
      end

      def render_application_js
        [
          'import "@hotwired/turbo-rails"',
          'import "railshx/app"',
          "",
        ].join("\n")
      end

      def render_application_css
        [
          "/* RailsHx app stylesheet. Keep app-facing CSS here; generated HHX owns structure. */",
          ":root {",
          "  --railshx-bg: #f6f3eb;",
          "  --railshx-ink: #14211d;",
          "  --railshx-accent: #f9733f;",
          "}",
          "",
          "body {",
          "  margin: 0;",
          "  min-height: 100vh;",
          "  background: radial-gradient(circle at 80% 15%, #fff0d8 0, transparent 28rem), var(--railshx-bg);",
          "  color: var(--railshx-ink);",
          "  font-family: ui-serif, Georgia, Cambria, \"Times New Roman\", serif;",
          "}",
          "",
          ".railshx-home {",
          "  min-height: 100vh;",
          "  display: grid;",
          "  place-items: center;",
          "  padding: 3rem;",
          "}",
          "",
          ".railshx-card {",
          "  max-width: 44rem;",
          "  padding: 3rem;",
          "  border: 1px solid rgba(20, 33, 29, 0.14);",
          "  border-radius: 2rem;",
          "  background: rgba(255, 255, 255, 0.82);",
          "  box-shadow: 0 2rem 5rem rgba(20, 33, 29, 0.12);",
          "}",
          "",
          ".railshx-eyebrow {",
          "  color: var(--railshx-accent);",
          "  font: 700 0.78rem/1.2 ui-sans-serif, system-ui, sans-serif;",
          "  letter-spacing: 0.12em;",
          "  text-transform: uppercase;",
          "}",
          "",
          ".railshx-card h1 {",
          "  margin: 0.25rem 0 1rem;",
          "  font-size: clamp(2.5rem, 7vw, 5rem);",
          "  line-height: 0.9;",
          "}",
          "",
        ].join("\n")
      end

      def render_importmap
        [
          'pin "application"',
          'pin "@hotwired/turbo-rails", to: "turbo.min.js"',
          'pin "railshx/app", to: "railshx/app.js"',
          'pin_all_from "app/javascript/railshx", under: "railshx"',
          "",
        ].join("\n")
      end

      def render_procfile
        [
          "dev: bundle exec rake hxruby:dev",
          "",
        ].join("\n")
      end

      def render_dev_runner
        [
          "#!/usr/bin/env bash",
          "set -euo pipefail",
          "",
          "exec bundle exec rake hxruby:dev",
          "",
        ].join("\n")
      end

      def render_prod_runner
        [
          "#!/usr/bin/env bash",
          "set -euo pipefail",
          "",
          "export RAILS_ENV=\"${RAILS_ENV:-production}\"",
          "export SECRET_KEY_BASE_DUMMY=\"${SECRET_KEY_BASE_DUMMY:-1}\"",
          "",
          "exec bundle exec rake hxruby:production",
          "",
        ].join("\n")
      end
    end
  end
end

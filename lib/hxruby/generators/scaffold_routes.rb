# frozen_string_literal: true

require_relative "common"
require_relative "inflections"

module HXRuby
  module Generators
    # The routes of a scaffold and their typed helpers.
    #
    # The route files belong to the whole app, so the scaffold only adds the
    # lines that its pages need, and says so. A second run adds nothing.
    #
    # - A Haxe route file that nobody changed since RailsHx wrote it: the line is
    #   added. After a change by hand the file stays as it is, and the scaffold
    #   prints the line.
    # - A `config/routes.rb` of Rails: the lines go below `RAILS_MARKER`, as
    #   `hxruby:install` does in `config/importmap.rb`. Lines that are there stay.
    class ScaffoldRoutes
      APP_ROUTES_PATH = "src_haxe/routes/AppRoutes.hx"
      EXTERN_PATH = "src_haxe/routes/Routes.hx"
      RAILS_ROUTES_PATH = "config/routes.rb"
      RAILS_DRAW = /^Rails\.application\.routes\.draw do[ \t]*\n/
      RAILS_MARKER = "  # RailsHx pages (added by hxruby:scaffold).\n"
      EXTERN_PLACEHOLDER = /^\t\/\/ (?:Generated route helpers will be written here|No named Rails routes found)\.\n/

      attr_reader :notices

      def initialize(names, root:, mode:, write:)
        @names = names
        @root = root
        @mode = mode
        @write = write
        @notices = []
      end

      # Writes or extends the route files. Returns true when it wrote a new
      # `AppRoutes.hx`.
      def run
        return explain_no_routes if @mode == "none"

        created = add_route
        add_helpers
        created
      end

      # `categoriesPath`, `newCategoryPath`, `editCategoryPath` or `categoryPath`.
      def helper(action)
        Common.haxe_method_name("#{helper_names.fetch(action)}_path")
      end

      def haxe_line(model: @names.model, controller: @names.controller, options: "")
        @names.namespace.reverse.reduce("resources(#{model}, #{controller}#{options});") do |route, part|
          "namespace(#{Common.haxe_string(part)}, { #{route} });"
        end
      end

      def rails_line(options: "")
        @names.namespace.reverse.reduce("resources :#{@names.collection}#{options}") do |route, part|
          "namespace(:#{part}) { #{route} }"
        end
      end

      def model_ref
        "#{@names.package("models")}.#{@names.model}"
      end

      def controller_ref
        "#{@names.package("controllers")}.#{@names.controller}"
      end

      # The page that shows the new records.
      def path
        "/#{[*@names.namespace, @names.collection].join("/")}"
      end

      private

      def helper_names
        @helper_names ||= begin
          member = [*@names.namespace, Inflections.singularize(@names.collection)].join("_")
          { index: @names.collection_route, new: "new_#{member}", edit: "edit_#{member}", show: member }
        end
      end

      def add_route
        return @write.call("docs/railshx/routes_snippet.md", render_snippet) && false if @mode == "snippet"

        haxe_owned = exist?(APP_ROUTES_PATH) || !exist?(RAILS_ROUTES_PATH) || Common.owned_file?(absolute(RAILS_ROUTES_PATH), @root)
        return add_rails_route if @mode == "rails" || !haxe_owned
        return add_haxe_route if exist?(APP_ROUTES_PATH)

        @write.call(APP_ROUTES_PATH, render_app_routes)
        true
      end

      def add_haxe_route
        source = File.read(absolute(APP_ROUTES_PATH))
        # The line of earlier releases had two of the seven actions.
        old = haxe_line(options: ", {only: [index, create]}")
        if source.include?(old)
          unless clean?(APP_ROUTES_PATH)
            @notices << "Kept the existing #{APP_ROUTES_PATH}, because it was changed by hand. The controller now has all seven actions: replace `#{old}` with `#{haxe_line}`."
            return
          end
          return change(APP_ROUTES_PATH, source.sub(old) { haxe_line }, "Changed the route in #{APP_ROUTES_PATH} to `#{haxe_line}`, because the controller now has all seven actions.")
        end
        return if source.match?(/\b#{Regexp.escape(controller_ref)}\b/)

        # `Category` and `Admin::Category` have the same class names, and one
        # file cannot import both.
        taken = source.scan(/^import [\w.]+\.(\w+);/).flatten
        imported = (taken & [@names.model, @names.controller]).empty?
        line = imported ? haxe_line : haxe_line(model: model_ref, controller: controller_ref)
        added = source.sub(/^(\s*)(static final \w+ = \{\n)(.*?)^\1\};/m) { "#{$1}#{$2}#{$3}#{$1}\t#{line}\n#{$1}};" }
        added = [controller_ref, model_ref].reduce(added) { |text, ref| add_import(text, ref) } if imported && added != source
        if added == source || !clean?(APP_ROUTES_PATH)
          @notices << "Kept the existing #{APP_ROUTES_PATH}, because it was changed by hand. Add `import #{controller_ref};` and `import #{model_ref};` to it, and this line to its `routes` block: #{haxe_line}"
          return
        end
        change(APP_ROUTES_PATH, added, "Added `#{line}` to #{APP_ROUTES_PATH}.")
      end

      # Before the first import that sorts after it.
      def add_import(source, ref)
        line = "import #{ref};\n"
        lines = source.lines
        index = lines.index { |other| other.start_with?("import ") && other > line } || lines.index { |other| other.start_with?("import ") } || 1
        lines.insert(index, line).join
      end

      def add_rails_route
        source = exist?(RAILS_ROUTES_PATH) && !File.symlink?(absolute(RAILS_ROUTES_PATH)) ? File.read(absolute(RAILS_ROUTES_PATH)) : ""
        old = rails_line(options: ", only: [:index, :create]")
        if source.include?(old)
          @notices << "The controller now has all seven actions. Replace `#{old}` with `#{rails_line}` in #{RAILS_ROUTES_PATH}."
          return
        end
        return if rails_route?(source)

        if source.scan(RAILS_DRAW).length != 1
          @notices << "Add `#{rails_line}` to #{RAILS_ROUTES_PATH}, then run `bundle exec rake hxruby:gen:routes`."
          return
        end
        change(RAILS_ROUTES_PATH, with_rails_block(source), "Added `#{rails_line}` to #{RAILS_ROUTES_PATH}.")
      end

      def with_rails_block(source)
        return source.sub(RAILS_MARKER) { "#{RAILS_MARKER}#{rails_block}" } if source.include?(RAILS_MARKER)

        source.sub(RAILS_DRAW) { "#{$&}#{RAILS_MARKER}#{rails_block}" }
      end

      # The lines that `rails generate scaffold` adds.
      def rails_block
        depth = @names.namespace.length + 1
        opening = @names.namespace.each_with_index.map { |part, index| "#{"  " * (index + 1)}namespace :#{part} do\n" }
        closing = (1...depth).map { |level| "#{"  " * level}end\n" }.reverse
        [*opening, "#{"  " * depth}resources :#{@names.collection}\n", *closing].join
      end

      def rails_route?(source)
        return true if source.include?(rails_line) && !@names.namespace.empty?

        source.include?(rails_block) || (@names.namespace.empty? && source.match?(/^ {0,2}resources[ (]:#{@names.collection}\b/))
      end

      # The helpers of the new routes, in the text of `hxruby:gen:routes`. The
      # pages call them, so the first compile needs them, and `rails routes` can
      # read a Haxe route only after that compile.
      def add_helpers
        unless exist?(EXTERN_PATH)
          @write.call(EXTERN_PATH, with_helpers(render_extern))
          return
        end

        source = File.read(absolute(EXTERN_PATH))
        added = with_helpers(source)
        return if added == source

        unless added && clean?(EXTERN_PATH)
          @notices << "Kept the existing #{EXTERN_PATH}, because it was changed by hand. #{@names.controller} needs Routes.#{helper(:index)}(): run `bundle exec rake hxruby:gen:routes`."
          return
        end
        change(EXTERN_PATH, added, "Added the helpers of the new routes to #{EXTERN_PATH}.")
      end

      def with_helpers(source)
        missing = helper_blocks.reject { |name, _block| source.include?("@:native(\"#{name}\")") }.values
        return source if missing.empty?

        source = source.sub(EXTERN_PLACEHOLDER, "")
        source = source.sub(/^(package [^\n]*;\n\n?)/) { "#{$1}import rails.routing.RouteParam;\n\n" } unless source.include?("import rails.routing.RouteParam;")
        added = source.sub(/^(extern class Routes \{\n)(.*)^\}\s*\z/m) { "#{$1}#{$2}#{"\n" unless $2.strip.empty?}#{missing.join("\n")}}\n" }
        added.include?(missing.first) ? added : nil
      end

      def helper_blocks
        paths = { index: path, new: "#{path}/new", edit: "#{path}/:id/edit", show: "#{path}/:id" }
        paths.flat_map do |action, pattern|
          %w[path url].map do |kind|
            name = "#{helper_names.fetch(action)}_#{kind}"
            params = pattern.include?(":id") ? "id:RouteParam" : ""
            [name, <<~HAXE.gsub(/^/, "\t")]
              @:native("#{name}")
              @:railsRoutePath("#{pattern}")
              public static function #{Common.haxe_method_name(name)}(#{params}):String;
            HAXE
          end
        end.to_h
      end

      def explain_no_routes
        @notices << "The pages use typed route helpers such as Routes.#{helper(:index)}(). Add `#{rails_line}` to the routes of the app, then run `bundle exec rake hxruby:gen:routes` before you compile."
        false
      end

      # Changes a file of the app. A file that RailsHx wrote and nobody changed
      # keeps its manifest entry, with the new checksum.
      def change(relative_path, content, notice)
        path = absolute(relative_path)
        Common.assert_canonical_inside_root!(path, @root, reject_leaf_symlink: true)
        if Common.pretend?
          @notices << notice
          return false
        end
        entry = Common.manifest_entry(Common.read_manifest(@root), @root, path)
        clean = entry && Common.manifest_checksum_matches?(entry, path)
        Common.write_without_following_symlinks(path, content)
        Common.record_manifest_entry(@root, path, content, kind: entry["kind"], source: entry["source"]) if clean
        @notices << notice
        false
      end

      # True when RailsHx wrote the file and nobody changed it.
      def clean?(relative_path)
        entry = Common.manifest_entry(Common.read_manifest(@root), @root, absolute(relative_path))
        !entry.nil? && Common.manifest_checksum_matches?(entry, absolute(relative_path))
      end

      def exist?(relative_path)
        File.exist?(absolute(relative_path)) || File.symlink?(absolute(relative_path))
      end

      def absolute(relative_path)
        File.join(@root, relative_path)
      end

      def render_app_routes
        <<~HAXE
          package routes;

          import #{controller_ref};
          import #{model_ref};
          import rails.macros.RoutesDsl.*;

          // The compiler writes config/routes.rb from this file. After a change, run
          // `bundle exec rake hxruby:gen:routes` to update the helpers in Routes.hx.
          @:railsRoutes
          class AppRoutes {
          \tstatic final routes = {
          \t\t#{haxe_line}
          \t};
          }
        HAXE
      end

      def render_extern
        <<~HAXE
          package routes;

          import rails.routing.RouteParam;

          // The typed helpers of the Rails routes. After a change of the routes, run
          // `bundle exec rake hxruby:gen:routes`.
          @:native("self")
          extern class Routes {
          }
        HAXE
      end

      def render_snippet
        <<~MARKDOWN
          # RailsHx Scaffold Routes Snippet

          This scaffold was generated with `--routes=snippet`, so RailsHx did not
          create a Haxe-owned `#{APP_ROUTES_PATH}` file or mutate
          `config/routes.rb`.

          ## Haxe-owned

          Create `#{APP_ROUTES_PATH}`:

          ```haxe
          #{render_app_routes.chomp}
          ```

          Then run `bundle exec rake hxruby:routes MODE=haxe-owned` after compile.

          ## Rails-owned

          Add the route to `config/routes.rb` yourself:

          ```ruby
          #{rails_line}
          ```

          Then run `bundle exec rake hxruby:routes MODE=rails-owned`.
        MARKDOWN
      end
    end
  end
end

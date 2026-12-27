# frozen_string_literal: true

require "optparse"
require_relative "common"

module HXRuby
  module Generators
    class Routes
      # The verbs that Rails knows (`ActionDispatch::Request::HTTP_METHODS`). The
      # table has no quotes, so a route with the name of a verb needs this list.
      VERBS = %w[
        OPTIONS GET HEAD POST PUT DELETE TRACE CONNECT PROPFIND PROPPATCH MKCOL COPY MOVE LOCK UNLOCK
        VERSION-CONTROL REPORT CHECKOUT CHECKIN UNCHECKOUT MKWORKSPACE UPDATE LABEL MERGE BASELINE-CONTROL
        MKACTIVITY ORDERPATCH ACL SEARCH MKCALENDAR PATCH LINK UNLINK QUERY
      ].freeze
      VERB_PATTERN = /(?:#{Regexp.union(VERBS)})(?:\|(?:#{Regexp.union(VERBS)}))*/

      # One line of `rails routes`: name, verbs, path, and target. The name and
      # the verbs can be blank. A path starts with "/" or with an optional
      # segment such as "(/:locale)".
      ROUTE_LINE = %r{\A\s*(?:(?!#{VERB_PATTERN}\s+[/(])(?<name>\w+)\s+)?(?:(?<verbs>#{VERB_PATTERN})\s+)?(?<uri>[/(]\S*)(?:\s+(?<target>.*?))?\s*\z}

      # The heading of a section, which Rails prints when an engine is mounted.
      SECTION_LINE = /\A\s*Routes for (?<owner>.+):\s*\z/

      # The controllers of Rails itself, whose `rails_*` helpers are not for an app.
      RAILS_CONTROLLERS = %r{\A(?:rails|active_storage|action_mailbox|turbo)/}

      # `super` is a keyword, but Haxe accepts it as the name of a parameter.
      PARAMETER_KEYWORDS = (Common.haxe_keywords - ["super"]).freeze

      # A named route, or a route without a name when `name` is nil. `owner` is
      # the engine of the route, or nil for a route of the application.
      Route = Data.define(:name, :uri, :target, :owner)

      def self.run(argv, input: nil)
        new(parse(argv), input: input).run
      end

      def self.render_from_rails_routes(input, package:, class_name:)
        new(
          {
            input: nil,
            output: "src_haxe/routes/Routes.hx",
            package: package,
            class_name: class_name,
            root: nil,
            force: false,
          },
          input: input
        ).render
      end

      def self.parse(argv)
        options = {
          input: nil,
          output: "src_haxe/routes/Routes.hx",
          package: "routes",
          class_name: "Routes",
          root: nil,
          force: false,
        }
        OptionParser.new do |parser|
          parser.on("--input PATH") { |value| options[:input] = value }
          parser.on("--output PATH") { |value| options[:output] = value }
          parser.on("--package NAME") { |value| options[:package] = value }
          parser.on("--class NAME") { |value| options[:class_name] = value }
          parser.on("--root PATH") { |value| options[:root] = value }
          parser.on("--force") { options[:force] = true }
        end.parse!(argv)
        options
      end

      def initialize(options, input: nil)
        @input = input
        @input_path = options.fetch(:input)
        @output_path = File.expand_path(options.fetch(:output))
        @output_root = File.expand_path(options.fetch(:root) || infer_output_root(@output_path))
        @package_name = options.fetch(:package)
        @class_name = options.fetch(:class_name)
        @force = options.fetch(:force)
      end

      def run
        old = File.file?(@output_path) ? helper_arguments(File.read(@output_path)) : {}
        source = render
        written = Common.write_file(@output_path, source, force: @force, root: @output_root, kind: "route_extern", source: "hxruby:routes")
        report_new_order(old, helper_arguments(source))
        written
      end

      def render
        input = @input || (@input_path ? File.read(File.expand_path(@input_path)) : $stdin.read)
        render_routes(parse_routes(input))
      end

      private

      # Haxe helper name to the names of its arguments.
      def helper_arguments(source)
        source.scan(/^\tpublic static function (\w+)\((.*)\):String;$/).to_h { |name, params| [name, params.scan(/(\w+):/).flatten] }
      end

      # Earlier releases put a glob after the other arguments, but Rails takes
      # them in the order of the path. All arguments have one type, so Haxe
      # accepts a call in the old order, and only this notice tells the author.
      def report_new_order(old, new)
        new.each do |name, params|
          before = old[name]
          next if before.nil? || before == params || before.sort != params.sort

          notice "#{name} now takes (#{params.join(", ")}) and not (#{before.join(", ")}): Rails reads the arguments in the order of the path. " \
            "Check each call, because Haxe accepts both orders."
        end
      end

      def self.infer_output_root(path)
        parts = File.expand_path(path).split(File::SEPARATOR)
        index = parts.index("src_haxe")
        return parts[0...index].join(File::SEPARATOR) unless index.nil?

        File.dirname(path)
      end

      def infer_output_root(path)
        self.class.infer_output_root(path)
      end

      # The first route of each name, in the order of the table. A later line
      # with the same name is another verb or another section.
      def parse_routes(input)
        routes = read_table(input)
        named = routes.select(&:name)
        kept = named.reject { |route| route.name.start_with?("rails_") }.uniq(&:name)
        report_skipped(routes, named, kept)
        report_optional_order(kept)
        kept.map { |route| { prefix: route.name, params: route_params(route.uri), path: route_path(route.uri) } }
      end

      def read_table(input)
        owner = nil
        input.each_line.filter_map do |line|
          if (section = SECTION_LINE.match(line))
            owner = section[:owner] == "application" ? nil : section[:owner]
            next
          end
          match = ROUTE_LINE.match(line)
          Route.new(name: match[:name], uri: match[:uri], target: match[:target].to_s, owner: owner) if match
        end
      end

      # A route that gets no helper must not disappear without a word: the
      # author would look for the reason in the Haxe compiler.
      def report_skipped(routes, named, kept)
        own = named.reject { |route| kept.include?(route) || route.target.match?(RAILS_CONTROLLERS) || route.target.empty? }
        own.select { |route| route.name.start_with?("rails_") }.uniq(&:name).each do |route|
          notice "skipped the route #{route.name} (#{route.uri}): the generator leaves out names that start with rails_, " \
            "which are the names of Rails itself. Rename the route with `as:`, or #{by_hand(route.name)}"
        end

        paths = named.map { |route| [route.owner, route.uri] }
        unnamed = routes.select { |route| route.name.nil? && route.target.match?(/\A[\w\/]+#\w+/) && !route.target.match?(RAILS_CONTROLLERS) }
        unnamed = unnamed.map { |route| [route.owner, route.uri] }.uniq - paths
        if unnamed.any?
          notice "no helper for #{list(unnamed.map(&:last))}: the route has no name, so Rails has no helper for it. " \
            "Add `as: :name` to the route in config/routes.rb."
        end

        report_engines(named, kept)
        report_direct(named)
      end

      # An engine keeps its helpers to itself: `list_path` exists in the code of
      # the engine only, and the application writes `blorgh.list_path`.
      def report_engines(named, kept)
        named.select(&:owner).reject { |route| route.name.start_with?("rails_") }.uniq { |route| [route.owner, route.name] }.group_by(&:owner).each do |owner, routes|
          proxy = named.find { |route| route.owner.nil? && route.target == owner }&.name || "engine_name"
          helpers, taken = routes.partition { |route| kept.include?(route) }.map { |part| part.map(&:name) }
          if helpers.any?
            notice "#{list(helpers.map { |name| "#{name}_path" })}: only the controllers and views of #{owner} have these helpers. " \
              "In the application, Rails raises NoMethodError: call them through the engine, such as `#{proxy}.#{helpers.first}_path` in Ruby."
          end
          next if taken.empty?

          notice "skipped #{list(taken)} of #{owner}: another section of `rails routes` has a route with the same name, and #{@class_name} " \
            "holds one helper for each name. For the engine, save its section of the table to a file and generate a second extern class " \
            "from it with `rails generate hxruby:routes --input`."
        end
      end

      def list(names)
        names.length > 5 ? "#{names.first(5).join(", ")} and #{names.length - 5} more" : names.join(", ")
      end

      # `rails routes` does not list the helpers of `direct`, so the names come
      # from the route files. `resolve` has no helper.
      def report_direct(named)
        files = Dir[File.join(@output_root, "config", "routes.rb"), File.join(@output_root, "config", "routes", "**", "*.rb")].sort
        names = files.flat_map { |file| File.read(file).scan(/^\s*direct[\s(]+[:"'](\w+)/).flatten }.uniq - named.map(&:name)
        names.each do |name|
          notice "skipped the `direct` route #{name}: `rails routes` does not list it, so the generator does not know its arguments. " \
            "To use it, #{by_hand(name)}"
        end
      end

      # Rails gives positional arguments to the segments from left to right. It
      # leaves out the optional ones only for a route without constraints and
      # globs, and only while `default_url_options` is empty. The arguments stay
      # positional here, because older generated helpers are called that way.
      def report_optional_order(routes)
        routes.each do |route|
          path = route.uri.sub(/\(\.:format\)\z/, "")
          # The last required segment: "after it" is a path whose optional segments make no difference.
          optional = path.index(/\([^)]*[:*]/)
          required = route_params(path).last
          next if path.start_with?("(") || optional.nil? || required.nil? || optional > path.rindex(/[:*]#{required}\b/)

          always = path.include?("*") || route.target.include?("{")
          notice "#{route.name}_path has an optional segment before a required one (#{path}). " \
            "#{always ? "Rails gives the first argument to the optional segment and raises UrlGenerationError" : "If default_url_options has other keys but not the one of that segment, Rails gives the first argument to the segment and raises UrlGenerationError"}. " \
            "Write two routes, one with the segment and one without it."
        end
      end

      def by_hand(name)
        "declare it in an extern class of your own: " \
          "@:native(\"self\") extern class AppRouteHelpers { @:native(\"#{name}_path\") static function #{Common.haxe_method_name("#{name}_path")}():String; }"
      end

      def notice(text)
        warn "[hxruby] gen:routes: #{text}"
      end

      # The required parameters, in the order of the path: Rails takes
      # positional arguments in that order.
      def route_params(uri)
        depth = 0
        required = uri.each_char.select do |char|
          depth += 1 if char == "("
          depth -= 1 if char == ")"
          depth.zero? && char != ")"
        end
        required.join.scan(/[:*]([A-Za-z_][A-Za-z0-9_]*)/).flatten.uniq
      end

      # The path pattern of the route without its format suffix, for
      # `@:railsRoutePath`. The compiler reads it to decide whether a helper can
      # return exactly "/", and passes the arguments by name when the pattern
      # starts with an optional segment. Nil when the pattern has a character
      # that is not in the list; the compiler then makes no assumption. A pattern
      # that starts with "(" is always recorded, because the arguments need it.
      def route_path(uri)
        path = uri.sub(/\(\.:format\)\z/, "")
        path if path.match?(%r{\A/[\w\-.~/:*()%+@!,;=&]*\z}) || path.match?(/\A\([^"\\]*\z/)
      end

      def render_routes(helpers)
        lines = [
          "package #{@package_name};",
          "",
          "import rails.routing.RouteParam;",
          "",
          "// Generated by HXRuby::Generators::Routes from Rails route output.",
          "//",
          "// Demonstrates: Rails-owned routes converted into typed Haxe extern methods.",
          "// Type safety: Haxe callers use named route helpers instead of hand-written",
          "// path strings; helper arity and required route params are checked at compile time.",
          "// IntelliSense: editors should complete named route helpers from this extern.",
          "// Ruby/Rails output: direct calls to Rails route helpers such as `todos_path`.",
          '@:native("self")',
          "extern class #{@class_name} {",
        ]

        haxe_names = haxe_method_names(helpers.flat_map { |helper| %w[path url].map { |kind| "#{helper.fetch(:prefix)}_#{kind}" } })
        helpers.each do |helper|
          append_helper(lines, "#{helper.fetch(:prefix)}_path", helper, haxe_names)
          append_helper(lines, "#{helper.fetch(:prefix)}_url", helper, haxe_names)
        end

        lines.pop if lines.last == ""
        lines << "\t// No named Rails routes found." if helpers.empty?
        lines << "}"
        lines << ""
        lines.join("\n")
      end

      # The Haxe name of each Ruby helper. Two Ruby names can give one Haxe name
      # (`v_1` and `v1`), and `_1x` gives a name that Haxe does not permit. Such
      # a helper keeps its Ruby name.
      def haxe_method_names(ruby_names)
        taken = {}
        ruby_names.to_h do |ruby_name|
          name = Common.haxe_method_name(ruby_name)
          if taken[name] || name.match?(/\A\d/)
            reason = taken[name] ? "#{taken[name]} already has the Haxe name #{name}" : "#{name} is no Haxe name"
            # The `_url` helper has the same name problem: one message is enough.
            notice "#{ruby_name} keeps its Ruby name in #{@class_name}, because #{reason}." if ruby_name.end_with?("_path")
            name = ruby_name
          end
          taken[name] = ruby_name
          [ruby_name, name]
        end
      end

      def append_helper(lines, ruby_name, helper, haxe_names)
        lines << "\t@:native(\"#{ruby_name}\")"
        lines << "\t@:railsRoutePath(\"#{helper.fetch(:path)}\")" if helper.fetch(:path)
        params = param_names(helper.fetch(:params)).map { |param| "#{param}:RouteParam" }
        lines << "\tpublic static function #{haxe_names.fetch(ruby_name)}(#{params.join(", ")}):String;"
        lines << ""
      end

      # The Haxe names of the parameters. The call does not use them, so a
      # keyword or a second use of one name gets a suffix.
      def param_names(params)
        params.each_with_object([]) do |param, names|
          name = Common.haxe_method_name(param)
          name = "_#{name}" if name.match?(/\A\d/)
          name += "Value" if PARAMETER_KEYWORDS.include?(name)
          name += "_" while names.include?(name)
          names << name
        end
      end
    end
  end
end

# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "model_names"

module HXRuby
  module Generators
    class Controller
      PACKAGE_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*(?:[.][A-Za-z_][A-Za-z0-9_]*)*\z/
      RESOURCE_ACTIONS = %w[index show new create edit update destroy].freeze
      HAXE_ROUTES_PATH = "src_haxe/routes/AppRoutes.hx"
      ACTION_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*\z/
      RAILS_VIEWS_HELP = "Write the views where Rails looks for them: app/views/posts, not app/views/controllers/posts"

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          name: nil,
          actions: [],
          output: ".",
          haxe_dir: "src_haxe/controllers",
          package: "controllers",
          templates: false,
          views_dir: "src_haxe/views",
          views_package: "views",
          model: nil,
          fields: "",
          routes: "snippet",
          rails_views: false,
          force: false,
        }
        parser = OptionParser.new do |opts|
          opts.banner = "Usage: hxruby:controller NAME [action ...] [options]"
          opts.on("--output PATH") { |value| options[:output] = value }
          opts.on("--haxe-dir PATH") { |value| options[:haxe_dir] = value }
          opts.on("--package NAME") { |value| options[:package] = value }
          opts.on("--templates") { options[:templates] = true }
          opts.on("--views-dir PATH") { |value| options[:views_dir] = value }
          opts.on("--views-package NAME") { |value| options[:views_package] = value }
          opts.on("--model NAME") { |value| options[:model] = value }
          opts.on("--fields FIELDS") { |value| options[:fields] = value }
          opts.on("--routes MODE", "Route mode: haxe, snippet, rails, or none") { |value| options[:routes] = value }
          opts.on("--rails-views", RAILS_VIEWS_HELP) { options[:rails_views] = true }
          opts.on("--force") { options[:force] = true }
        end
        remaining = parser.parse!(argv)
        options[:name] = remaining.shift
        options[:actions] = remaining
        raise Error, "Missing required controller NAME" if options[:name].to_s.empty?

        options
      end

      def initialize(options)
        @namespace, name = split_namespace(options.fetch(:name))
        @controller_name = class_name(name)
        ModelNames.check_namespace!(@namespace, @controller_name)
        namespace = @namespace
        @actions = normalize_actions(options.fetch(:actions))
        @output_dir = File.expand_path(options.fetch(:output))
        @haxe_dir = File.join(Common.safe_relative_path(options.fetch(:haxe_dir), label: "--haxe-dir"), *namespace)
        @package_name = [options.fetch(:package), *namespace].join(".")
        @with_templates = options.fetch(:templates)
        @views_dir = File.join(Common.safe_relative_path(options.fetch(:views_dir), label: "--views-dir"), *namespace)
        @views_package = [options.fetch(:views_package), *namespace].join(".")
        @names = ModelNames.new(options.fetch(:model), root: @output_dir) if options.fetch(:model)
        @model_name = @names&.model
        @fields = Common.split_csv(options.fetch(:fields))
        @route_mode = validate_route_mode(options.fetch(:routes))
        @rails_views = options.fetch(:rails_views)
        @force = options.fetch(:force)
        @resource_name = @names&.resource
        @collection_name = @names&.collection
        validate_static_options!
      end

      def run
        Common.assert_views_free!(@output_dir, view_actions.map { |action| template_path(action) }) if @with_templates && @rails_views
        write(File.join(@haxe_dir, "#{@controller_name}.hx"), render_controller, kind: "haxe_controller_source")
        write_views if @with_templates
        explain_routes unless @route_mode == "none"
      end

      private

      def write_views
        view_actions.each do |action|
          write(
            File.join(@views_dir, controller_view_dir, "#{view_class(action)}.hx"),
            render_view(action),
            kind: "haxe_view_source"
          )
        end
      end

      # The generator does not change a route file. Without these lines nothing
      # says that the new pages have no address yet.
      def explain_routes
        haxe = File.file?(File.join(@output_dir, HAXE_ROUTES_PATH))
        # A route of `resources` such as `posts/:id` would also match `posts/archive`.
        resources = @model_name ? @actions & RESOURCE_ACTIONS : []
        lines = (@actions - resources).map { |action| haxe ? haxe_route(action) : "get #{Common.haxe_string("#{controller_view_dir}/#{action}")}" }
        lines << resources_line(haxe, resources) unless resources.empty?
        @namespace.reverse_each do |part|
          opening, closing = haxe ? ["namespace(#{Common.haxe_string(part)}, {", "});"] : ["namespace :#{part} do", "end"]
          lines = [opening, *lines.map { |line| "  #{line}" }, closing]
        end
        puts "[hxruby:controller] Add the routes to #{haxe ? HAXE_ROUTES_PATH : "config/routes.rb"}, then run `bundle exec rake #{haxe ? "hxruby:compile hxruby:gen:routes" : "hxruby:gen:routes"}`:"
        lines.each { |line| puts "  #{line}" }
      end

      def haxe_route(action)
        "get(#{Common.haxe_string("#{controller_view_dir}/#{action}")}, to(#{@package_name}.#{@controller_name}, #{method_name(action)}));"
      end

      def resources_line(haxe, actions)
        return "resources :#{controller_view_dir}, only: [#{actions.map { |action| ":#{action}" }.join(", ")}]" unless haxe

        "resources(#{model_ref}, #{@package_name}.#{@controller_name}, {only: [#{actions.map { |action| method_name(action) }.join(", ")}]});"
      end

      # `new` is a Haxe keyword, so the function has another name in Haxe.
      def method_name(action)
        action == "new" ? "newAction" : action
      end

      def validate_static_options!
        raise Error, "Controller name must be a safe Haxe class name" unless @controller_name.match?(/\A[A-Z][A-Za-z0-9_]*Controller\z/)
        raise Error, "--package must be a safe Haxe package" unless @package_name.match?(PACKAGE_PATTERN)
        raise Error, "--views-package must be a safe Haxe package" unless @views_package.match?(PACKAGE_PATTERN)
        @fields.each do |field|
          raise Error, "--fields entries must be safe Haxe field names" unless field.match?(ACTION_PATTERN)
        end
      end

      def normalize_actions(actions)
        normalized = actions.map { |action| action == "new" ? action : Common.haxe_identifier(action, fallback: "index") }
        normalized = ["index"] if normalized.empty?
        normalized.each do |action|
          raise Error, "Controller actions must be safe Haxe method names" unless action.match?(ACTION_PATTERN)
        end
        normalized.uniq
      end

      # The namespace of `Admin::Reports`. Without `::`, a path such as
      # `admin/reports` is the name `AdminReportsController`, as in earlier
      # releases. The scaffold writes both parts itself.
      def split_namespace(raw)
        return [[], raw] unless raw.to_s.include?("::")

        ModelNames.split_namespace(raw)
      end

      # The create action of a model redirects, so it has no view.
      def view_actions
        @model_name ? @actions - ["create"] : @actions
      end

      def model_ref
        "#{@names.package("models")}.#{@model_name}"
      end

      def class_name(raw)
        name = raw.to_s
        name = Common.class_name_from_path(name) unless name.match?(/\A[A-Z]/)
        name.end_with?("Controller") ? name : "#{name}Controller"
      end

      def validate_route_mode(value)
        mode = value.to_s
        return mode if %w[haxe snippet rails none].include?(mode)

        raise Error, "Invalid --routes #{value.inspect}. Expected haxe, snippet, rails, or none."
      end

      def write(relative_path, content, kind:)
        Common.write_file(
          File.join(@output_dir, relative_path),
          content,
          force: @force,
          root: @output_dir,
          kind: kind,
          source: "hxruby:controller"
        )
      end

      def render_controller
        imports = []
        imports << "import #{model_ref};" if @model_name
        imports << "import rails.macros.ControllerDsl.*;" if @with_templates || (@model_name && @actions.include?("create"))
        imports << "import routes.Routes;" if @route_mode == "rails" && @actions.include?("create")
        view_actions.each { |action| imports << "import #{@views_package}.#{controller_view_package}.#{view_class(action)};" } if @with_templates
        [
          "package #{@package_name};",
          "",
          *imports.sort,
          "",
          "// Add filters with `static final lifecycle = { beforeAction(requireLogin); };`.",
          "@:railsController",
          "class #{@controller_name} extends rails.action_controller.Base {",
          *@actions.flat_map { |action| render_action(action) },
          "}",
          "",
        ].join("\n")
      end

      def render_action(action)
        body = if @model_name && action == "index" && @with_templates
                 [
                   "\t\tvar #{@collection_name} = #{@model_name}.all().toArray();",
                   "\t\trenderView(#{view_class(action)}, {title: #{Common.haxe_string("#{@controller_name}##{action}")}, #{@collection_name}: #{@collection_name}});",
                 ]
               elsif @model_name && action == "index"
                 [
                   "\t\tvar #{@collection_name} = #{@model_name}.all().toArray();",
                   "\t\trender({json: #{@collection_name}});",
                 ]
               elsif @model_name && action == "create"
                 [
                   "\t\tvar #{@resource_name} = #{@model_name}.create(permit(#{@model_name}, [#{@fields.join(", ")}]));",
                   redirect_line,
                 ]
               elsif @with_templates
                 ["\t\trenderView(#{view_class(action)}, {title: #{Common.haxe_string("#{@controller_name}##{action}")}});"]
               else
                 ["\t\trender({plain: #{Common.haxe_string("#{@controller_name}##{action}")}});"]
               end

        [
          ("\t@:native(\"new\")" if action == "new"),
          "\tpublic function #{method_name(action)}() {",
          *body,
          "\t}",
          "",
        ].compact
      end

      def redirect_line
        if @route_mode == "rails"
          "\t\tredirectTo(Routes.#{Common.haxe_method_name(@names.collection_route)}Path());"
        else
          "\t\tredirectToOptions({action: \"index\"});"
        end
      end

      def render_view(action)
        body = if @model_name && action == "index"
                 render_model_index_view_body
               else
                 [
                   "\t\treturn <main class=\"railshx-generated-view\">",
                   "\t\t\t<h1>${title}</h1>",
                   "\t\t\t<p>This view is authored in typed Rails HHX and emitted as Rails ERB.</p>",
                   "\t\t</main>;",
                 ]
               end
        [
          "package #{@views_package}.#{controller_view_package};",
          "",
          ("import #{model_ref};" if @model_name && action == "index"),
          "import rails.action_view.HtmlNode;",
          "",
          "// The compiler writes this view to app/views/#{template_path(action)}.html.erb.",
          "@:railsTemplate(#{Common.haxe_string(template_path(action))})",
          "class #{view_class(action)} {",
          "\tpublic static function render(#{view_params(action)}):HtmlNode {",
          *body,
          "\t}",
          "}",
          "",
        ].compact.join("\n")
      end

      def render_model_index_view_body
        row = if @fields.first
                "\t\t\t\t\t<li>\${#{@resource_name}.#{@fields.first}}</li>"
              else
                "\t\t\t\t\t<li>Generated #{@model_name} row</li>"
              end
        [
          "\t\treturn <main class=\"railshx-generated-view\">",
          "\t\t\t<h1>${title}</h1>",
          "\t\t\t<p>This scaffold view receives typed #{@model_name} records from the controller.</p>",
          "\t\t\t<ul>",
          "\t\t\t\t<for \${#{@resource_name} in #{@collection_name}}>",
          row,
          "\t\t\t\t</for>",
          "\t\t\t</ul>",
          "\t\t</main>;",
        ]
      end

      # The parameters of `render` are the locals that the controller must pass.
      def view_params(action)
        records = ", #{@collection_name}:Array<#{@model_name}>" if @model_name && action == "index"
        "title:String#{records}"
      end

      def controller_view_dir
        Common.file_name(@controller_name.delete_suffix("Controller"))
      end

      def controller_view_package
        Common.haxe_identifier(controller_view_dir)
      end

      def view_class(action)
        "#{Common.class_name_from_path(action)}View"
      end

      def template_path(action)
        return [*@namespace, controller_view_dir, action].join("/") if @rails_views

        "#{@package_name.tr('.', '/')}/#{controller_view_dir}/#{action}"
      end
    end
  end
end

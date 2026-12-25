# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "model_names"
require_relative "test_adapter"

module HXRuby
  module Generators
    class Mailer
      PACKAGE_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*(?:[.][A-Za-z_][A-Za-z0-9_]*)*\z/
      NAME_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*\z/
      RAILS_VIEWS_HELP = "Write the views where Rails looks for them: app/views/user_mailer, not app/views/mailers/user_mailer"

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          name: nil,
          action: "welcome",
          output: ".",
          haxe_dir: "src_haxe/mailers",
          package: "mailers",
          views_dir: "src_haxe/views",
          views_package: "views",
          previews_dir: "src_haxe/previews",
          previews_package: "previews",
          tests_dir: "test_haxe/mailers",
          tests_package: "test_haxe.mailers",
          test_adapter: "minitest",
          skip_preview: false,
          skip_test: false,
          rails_views: false,
          force: false,
        }
        parser = OptionParser.new do |opts|
          opts.banner = "Usage: hxruby:mailer NAME [action] [options]"
          opts.on("--output PATH") { |value| options[:output] = value }
          opts.on("--haxe-dir PATH") { |value| options[:haxe_dir] = value }
          opts.on("--package NAME") { |value| options[:package] = value }
          opts.on("--views-dir PATH") { |value| options[:views_dir] = value }
          opts.on("--views-package NAME") { |value| options[:views_package] = value }
          opts.on("--previews-dir PATH") { |value| options[:previews_dir] = value }
          opts.on("--previews-package NAME") { |value| options[:previews_package] = value }
          opts.on("--tests-dir PATH") { |value| options[:tests_dir] = value }
          opts.on("--tests-package NAME") { |value| options[:tests_package] = value }
          opts.on("--test-adapter ADAPTER", "minitest, rspec, or auto") { |value| options[:test_adapter] = value }
          opts.on("--skip-preview") { options[:skip_preview] = true }
          opts.on("--rails-views", RAILS_VIEWS_HELP) { options[:rails_views] = true }
          opts.on("--skip-test") { options[:skip_test] = true }
          opts.on("--force") { options[:force] = true }
        end
        remaining = parser.parse!(argv)
        options[:name] = remaining.shift
        options[:action] = remaining.shift || options[:action]
        raise Error, "Missing required mailer NAME" if options[:name].to_s.empty?

        options
      end

      def initialize(options)
        @namespace, name = split_namespace(options.fetch(:name))
        @mailer_name = class_name(name)
        ModelNames.check_namespace!(@namespace, @mailer_name)
        # Rails finds the views of a mail without a template option only here. A
        # mailer without a namespace keeps the location of earlier releases.
        @rails_views = options.fetch(:rails_views) || @namespace.any?
        @action = Common.haxe_identifier(options.fetch(:action), fallback: "welcome")
        @output_dir = File.expand_path(options.fetch(:output))
        @haxe_dir = File.join(Common.safe_relative_path(options.fetch(:haxe_dir), label: "--haxe-dir"), *@namespace)
        @package_name = [options.fetch(:package), *@namespace].join(".")
        @views_dir = File.join(Common.safe_relative_path(options.fetch(:views_dir), label: "--views-dir"), *@namespace)
        @views_package = [options.fetch(:views_package), *@namespace].join(".")
        @previews_dir = File.join(Common.safe_relative_path(options.fetch(:previews_dir), label: "--previews-dir"), *@namespace)
        @previews_package = [options.fetch(:previews_package), *@namespace].join(".")
        @tests_dir = File.join(Common.safe_relative_path(options.fetch(:tests_dir), label: "--tests-dir"), *@namespace)
        @tests_package = [options.fetch(:tests_package), *@namespace].join(".")
        @test_adapter = TestAdapter.resolve(options.fetch(:test_adapter), root: @output_dir)
        @skip_preview = options.fetch(:skip_preview)
        @skip_test = options.fetch(:skip_test)
        @force = options.fetch(:force)
        validate_static_options!
      end

      def run
        Common.assert_views_free!(@output_dir, ["#{template_base}.html.erb", "#{template_base}.text.erb"]) if @rails_views
        write(File.join(@haxe_dir, "#{@mailer_name}.hx"), render_mailer, kind: "haxe_mailer_source")
        write(File.join(@views_dir, mailer_view_dir, "#{html_view_class}.hx"), render_html_view, kind: "haxe_mailer_view_source")
        write(File.join(@views_dir, mailer_view_dir, "#{text_view_class}.hx"), render_text_view, kind: "haxe_mailer_view_source")
        write(File.join(@previews_dir, "#{preview_class}.hx"), render_preview, kind: "haxe_mailer_preview_source") unless @skip_preview
        write(File.join(@tests_dir, "#{test_class}.hx"), render_test, kind: "haxe_rails_test_source") unless @skip_test
      end

      private

      def validate_static_options!
        raise Error, "Mailer name must be a safe Haxe class name" unless @mailer_name.match?(/\A[A-Z][A-Za-z0-9_]*Mailer\z/)
        raise Error, "Mailer action must be a safe Haxe method name" unless @action.match?(NAME_PATTERN)
        [@package_name, @views_package, @previews_package, @tests_package].each do |package_name|
          raise Error, "Haxe package names must be safe dot-separated identifiers" unless package_name.match?(PACKAGE_PATTERN)
        end
      end

      # As in the controller generator: only `::` starts a namespace, and a path
      # such as `admin/notice` keeps the name `AdminNoticeMailer`. The Rails
      # command always gives the form with `::`.
      def split_namespace(raw)
        raw.to_s.include?("::") ? ModelNames.split_namespace(raw) : [[], raw]
      end

      def class_name(raw)
        name = raw.to_s
        name = Common.class_name_from_path(name) unless name.match?(/\A[A-Z]/)
        name.end_with?("Mailer") ? name : "#{name}Mailer"
      end

      def write(relative_path, content, kind:)
        Common.write_file(
          File.join(@output_dir, relative_path),
          content,
          force: @force,
          root: @output_dir,
          kind: kind,
          source: "hxruby:mailer"
        )
      end

      def render_mailer
        [
          "package #{@package_name};",
          "",
          "import rails.action_mailer.MailLayout;",
          "import rails.action_mailer.MessageDelivery;",
          "import rails.macros.MailerDsl.*;",
          "import #{view_package}.#{html_view_class};",
          "import #{view_package}.#{text_view_class};",
          "",
          "typedef #{params_type} = {",
          "\tvar email:String;",
          "\tvar name:String;",
          "\tvar message:String;",
          "}",
          "",
          "// Generated by HXRuby::Generators::Mailer.",
          "// Demonstrates: a typed RailsHx ActionMailer source file. Haxe owns",
          "// the params typedef and HHX template contracts; Rails receives a normal",
          "// ActionMailer::Base subclass plus ERB templates after compilation.",
          "// Type safety: @:railsMailerParams generates withParams(...) and p.<field>",
          "// tokens, so callers cannot omit required params and mailer code reads",
          "// params through typed MailParam<T> refs instead of Dynamic hashes.",
          "@:railsMailer",
          "@:railsMailerParams(#{params_type})",
          "class #{@mailer_name} extends rails.action_mailer.Base {",
          "\tpublic function #{@action}():MessageDelivery {",
          "\t\treturn mailViews({",
          "\t\t\tto: param(p.email),",
          "\t\t\tfrom: \"team@example.test\",",
          "\t\t\tsubject: \"#{subject}\",",
          "\t\t\tlayout: MailLayout.none()",
          "\t\t}, {html: #{html_view_class}, text: #{text_view_class}}, {",
          "\t\t\tname: param(p.name),",
          "\t\t\tmessage: param(p.message),",
          "\t\t\tproductName: \"RailsHx\"",
          "\t\t});",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_html_view
        [
          "package #{view_package};",
          "",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated by HXRuby::Generators::Mailer.",
          "// Demonstrates: typed HHX mailer HTML. The compiler emits ordinary ERB",
          "// under app/views/#{template_base}.html.erb; no raw ERB is authored here.",
          "@:railsTemplate(#{Common.haxe_string(template_base)})",
          "class #{html_view_class} {",
          "\tpublic static function render(name:String, message:String, productName:String):HtmlNode {",
          "\t\treturn <section class=\"mail-shell\">",
          "\t\t\t<h1>Hello ${name}</h1>",
          "\t\t\t<p>${message}</p>",
          "\t\t\t<p>Sent from ${productName}.</p>",
          "\t\t</section>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_text_view
        [
          "package #{view_package};",
          "",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated by HXRuby::Generators::Mailer.",
          "// Demonstrates: typed HHX for a text-part template. Rails still receives",
          "// a normal .text.erb artifact generated from this Haxe source.",
          # The path names the `.text.erb` file. Without `.erb` the compiler adds
          # `.html.erb` and writes `welcome.text.html.erb`, which Rails reads as
          # an HTML template named `welcome.text`: the text part has no template.
          "@:railsTemplate(#{Common.haxe_string("#{template_base}.text.erb")})",
          "class #{text_view_class} {",
          "\tpublic static function render(name:String, message:String, productName:String):HtmlNode {",
          "\t\treturn <>Hello ${name}\\n${message}\\nSent from ${productName}.</>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_preview
        [
          "package #{@previews_package};",
          "",
          "import #{@package_name}.#{@mailer_name};",
          "import rails.action_mailer.MessageDelivery;",
          "",
          "// Generated by HXRuby::Generators::Mailer.",
          "// Demonstrates: a Haxe-authored ActionMailer preview. Rails discovers the",
          "// generated Ruby under test/mailers/previews after `bundle exec rake hxruby:compile`.",
          "@:railsMailerPreview",
          "class #{preview_class} extends rails.action_mailer.Preview {",
          "\tpublic function #{@action}():MessageDelivery {",
          "\t\treturn #{@mailer_name}.withParams({",
          "\t\t\temail: \"preview@example.test\",",
          "\t\t\tname: \"Preview User\",",
          "\t\t\tmessage: \"Previewed through typed RailsHx mailer params.\"",
          "\t\t}).#{@action}();",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_test
        [
          "package #{@tests_package};",
          "",
          "import #{@package_name}.#{@mailer_name};",
          "import rails.test.Assert.*;",
          "import rails.test.Dsl.*;",
          "import rails.test.ModelTestCase;",
          "",
          "// Generated by HXRuby::Generators::Mailer.",
          "// Demonstrates: a Haxe-authored #{TestAdapter.framework_name(@test_adapter)} source file for the mailer.",
          "// The compiler emits an ordinary test artifact under #{TestAdapter.output_root(@test_adapter)}/**.",
          "// Rails builds a mail lazily: the first read of the mail renders both",
          "// templates, so a missing template or a wrong local fails this test.",
          TestAdapter.metadata_line(@test_adapter),
          "@:railsTest(\"#{test_artifact_path}\")",
          "class #{test_class} extends ModelTestCase {",
          "\t@:railsTests",
          "\tstatic function define():Void {",
          "\t\ttest(\"typed parameterized mailer renders both parts\", () -> {",
          "\t\t\tvar mail = #{@mailer_name}.withParams({",
          "\t\t\t\temail: \"reader@example.test\",",
          "\t\t\t\tname: \"Reader\",",
          "\t\t\t\tmessage: \"Generated mailer test\"",
          "\t\t\t}).#{@action}();",
          "",
          "\t\t\tequal(\"#{subject}\", mail.subject());",
          "\t\t\tequal([\"reader@example.test\"], mail.to());",
          "\t\t\tequal([\"team@example.test\"], mail.from());",
          "\t\t\tvar html = mail.htmlPart().body().decoded();",
          "\t\t\tincludes(html, \"<h1>Hello Reader</h1>\");",
          "\t\t\tincludes(html, \"<p>Generated mailer test</p>\");",
          "\t\t\tvar text = mail.textPart().body().decoded();",
          "\t\t\tincludes(text, \"Hello Reader\");",
          "\t\t\tincludes(text, \"Generated mailer test\");",
          "\t\t});",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def view_package
        "#{@views_package}.#{mailer_view_package}"
      end

      def mailer_view_package
        Common.file_name(@mailer_name)
      end

      def mailer_view_dir
        mailer_view_package.tr(".", "/")
      end

      def template_base
        [*(@rails_views ? @namespace : ["mailers"]), Common.file_name(@mailer_name), Common.file_name(@action)].join("/")
      end

      def html_view_class
        "#{action_class}EmailHtmlView"
      end

      def text_view_class
        "#{action_class}EmailTextView"
      end

      def params_type
        @params_type ||= begin
          name = "#{action_class}MailerParams"
          declared_by_other_mailer?(name) ? "#{@mailer_name.delete_suffix("Mailer")}#{name}" : name
        end
      end

      # Two mailers of one package share the names of their types, and Haxe does
      # not compile a second `WelcomeMailerParams`.
      def declared_by_other_mailer?(type)
        Dir.glob(File.join(@output_dir, @haxe_dir, "*.hx")).any? do |path|
          File.basename(path) != "#{@mailer_name}.hx" && File.read(path).match?(/^typedef #{Regexp.escape(type)}\b/)
        end
      end

      def preview_class
        "#{@mailer_name}Preview"
      end

      def test_class
        "#{@mailer_name}#{TestAdapter.class_suffix(@test_adapter)}"
      end

      def test_artifact_path
        "#{["mailers", *@namespace, Common.file_name(@mailer_name)].join("/")}_haxe_#{TestAdapter.file_suffix(@test_adapter)}"
      end

      def action_class
        Common.class_name_from_path(@action)
      end

      def subject
        "#{human_action} from typed RailsHx"
      end

      def human_action
        @action.gsub(/_+/, " ").split.map(&:capitalize).join(" ")
      end

    end
  end
end

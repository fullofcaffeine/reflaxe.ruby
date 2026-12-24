# frozen_string_literal: true

require_relative "common"
require_relative "scaffold_resource"

module HXRuby
  module Generators
    # The `--hotwire` part of a scaffold: a stream contract that the create
    # action, the index page and the browser tests share.
    class ScaffoldHotwire
      BUILD_PATH = "hotwire-hooks.hxml"

      attr_reader :notices

      def initialize(resource, root:, write:)
        @resource = resource
        @output_dir = root
        @write = write
        @notices = []
      end

      # Path to source of each file. `row_lines` is the markup of one row.
      def sources(row_lines, tests:)
        shared = names.directory("src_haxe/shared")
        files = {
          "#{shared}/#{hooks}.hx" => render_hooks,
          "#{shared}/#{contract}.hx" => render_contract,
          "src_haxe/views/#{views_path}/#{row_view}.hx" => render_row(row_lines),
          "#{names.directory("src_haxe/tools")}/Export#{model}HotwireHooks.hx" => render_exporter,
        }
        files["#{names.directory("test_haxe/controllers")}/#{test_class}.hx"] = render_test if tests
        files
      end

      # `hotwire-hooks.hxml` is one file for all `--hotwire` scaffolds of the
      # app: `haxe hotwire-hooks.hxml` runs the exporter of each.
      #
      # - Absent: write it.
      # - It runs this exporter already: keep it.
      # - It is the unedited file of an earlier scaffold (the manifest
      #   checksum matches): add a `--next` block for this exporter.
      # - Anything else is the user's file. Keep it, also with `--force`, and
      #   print the block to add.
      def write_export_build
        path = File.join(@output_dir, BUILD_PATH)
        unless File.exist?(path) || File.symlink?(path)
          @write.call(BUILD_PATH, render_export_build)
          return
        end

        existing = File.symlink?(path) ? nil : File.read(path)
        return if existing&.match?(/(?<![A-Za-z0-9_.])#{Regexp.escape(exporter_ref)}(?![A-Za-z0-9_])/)

        entry = existing && Common.manifest_entry(Common.read_manifest(@output_dir), @output_dir, path)
        if entry && Common.manifest_checksum_matches?(entry, path)
          merged = "#{blocks_without_run(existing).rstrip}\n\n--next\n#{render_export_build}"
          @write.call(BUILD_PATH, merged)
          return
        end

        @notices << "Kept the existing #{BUILD_PATH}. It does not export the #{model} hooks yet. Add these lines to the end of it:"
        ["--next", *render_export_build.lines.map(&:chomp)].each { |line| @notices << "  #{line}" }
        if existing&.match?(/^\s*--run\b/)
          @notices << "First replace each `--run <class>` line of it with `--main <class>` and `--interp`: Haxe gives every line after `--run` to that program as an argument."
        end
      end

      def hooks
        "#{model}HotwireHooks"
      end

      def hooks_ref
        "#{shared_package}.#{hooks}"
      end

      def contract
        "#{model}HotwireContract"
      end

      def contract_ref
        "#{shared_package}.#{contract}"
      end

      def test_ref
        "#{names.package("test_haxe.controllers")}.#{test_class}"
      end

      private

      attr_reader :resource

      def names
        resource.names
      end

      def model
        resource.model
      end

      def record
        resource.record
      end

      def resource_name
        names.resource
      end

      def views_path
        [*names.namespace, names.collection].join("/")
      end

      def shared_package
        names.package("shared")
      end

      def tools_package
        names.package("tools")
      end

      # The stream and the DOM id. A namespace keeps two resources apart.
      def dom_name
        [*names.namespace, names.collection].join("_")
      end

      def exporter_ref
        "#{tools_package}.Export#{model}HotwireHooks"
      end

      def row_view
        "#{model}RowView"
      end

      def row_locals
        "#{model}RowLocals"
      end

      def test_class
        "#{names.ruby_class.delete(":")}HotwireHaxeTest"
      end

      # Older scaffolds wrote `--run <class>`. Haxe gives everything after
      # `--run` to the program, so a `--next` block after it never runs.
      # `--main <class>` with `--interp` is the same run without that rule.
      def blocks_without_run(build)
        build.gsub(/^--run[ \t]+(\S+)[ \t]*$/) { "--main #{Regexp.last_match(1)}\n--interp" }
      end

      def render_export_build
        [
          "-cp src_haxe",
          "-lib railshx.client",
          "--main #{exporter_ref}",
          "--interp",
          "",
        ].join("\n")
      end

      def render_hooks
        [
          "package #{shared_package};",
          "",
          "/**",
          "\tBrowser-safe selectors for the generated #{model} realtime resource.",
          "",
          "\tThe macro derives typed accessors shared by HHX, Haxe browser code,",
          "\tand Playwright without importing the server-only row template.",
          "**/",
          "@:hotwireHooks",
          "class #{hooks} {",
          "\tstatic final stream:#{model}HotwireStream = \"#{dom_name}\";",
          "\tstatic final target:#{model}HotwireDomId = \"#{dom_name}_list\";",
          "\tstatic final ready:#{model}HotwireSelector = \"turbo-cable-stream-source[connected]\";",
          "}",
          "",
          "abstract #{model}HotwireStream(String) from String to String {}",
          "abstract #{model}HotwireDomId(String) from String to String {}",
          "abstract #{model}HotwireSelector(String) from String to String {}",
          "",
        ].join("\n")
      end

      def render_contract
        [
          "package #{shared_package};",
          "",
          "import #{resource.model_ref};",
          "import rails.action_view.Template;",
          "import rails.turbo.TurboStreams;",
          "import #{shared_package}.#{hooks};",
          "import #{resource.views_package}.#{row_view};",
          "import #{resource.views_package}.#{row_view}.#{row_locals};",
          "",
          "/**",
          "\tServer-side stream, target, template, and locals contract.",
          "",
          "\tGenerated controller actions call `broadcastCreated` only after",
          "\tActiveRecord confirms persistence; Rails receives an ordinary",
          "\tTurbo::StreamsChannel server-rendered partial broadcast.",
          "**/",
          "@:hotwireContract",
          "class #{contract} {",
          "\tstatic final stream = #{hooks}.streamName();",
          "\tstatic final target = #{hooks}.targetId();",
          "\tstatic final row:Template<#{row_locals}> = Template.of(#{row_view});",
          "",
          "\tpublic static inline function rowLocals(#{record}:#{model}):#{row_locals} {",
          "\t\treturn {#{record}: #{record}};",
          "\t}",
          "",
          "\tpublic static inline function broadcastCreated(#{record}:#{model}):Void {",
          "\t\tTurboStreams.broadcastPrependTo(streamName(), streamTarget(), rowTemplate(), rowLocals(#{record}));",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_row(row_lines)
        <<~HAXE
          package #{resource.views_package};

          import #{resource.model_ref};
          import rails.action_view.HtmlNode;
          import routes.Routes;

          typedef #{row_locals} = {
          \tvar #{record}:#{model};
          }

          /** One row of the index page, also for the Turbo broadcasts. **/
          @:railsTemplate("#{views_path}/_#{resource_name}")
          class #{row_view} {
          \tpublic static function render(#{record}:#{model}):HtmlNode {
          \t\treturn <div>
          #{row_lines.map { |line| "\t\t\t#{line}" }.join("\n")}
          \t\t</div>;
          \t}
          }
        HAXE
      end

      def render_exporter
        [
          "package #{tools_package};",
          "",
          "import haxe.Json;",
          "import #{shared_package}.#{hooks};",
          "import StringTools;",
          "import sys.FileSystem;",
          "import sys.io.File;",
          "",
          "/** Exports the macro-derived selectors consumed by Playwright. */",
          "class Export#{model}HotwireHooks {",
          "\tpublic static function main():Void {",
          "\t\tif (!FileSystem.exists(\"test\")) FileSystem.createDirectory(\"test\");",
          "\t\tif (!FileSystem.exists(\"test/e2e\")) FileSystem.createDirectory(\"test/e2e\");",
          "\t\tfinal path = \"test/e2e/#{[*names.namespace, resource_name].join("_")}_hotwire_hooks.ts\";",
          "\t\tfinal owner = \"// Generated from #{shared_package}.#{hooks}; do not edit.\";",
          "\t\t// The exporter may refresh its own artifact, but must not take over",
          "\t\t// an app-owned Playwright module at the deterministic output path.",
          "\t\tif (FileSystem.exists(path) && !StringTools.startsWith(File.getContent(path), owner))",
          "\t\t\tthrow \"Refusing to overwrite non-RailsHx-owned Hotwire hook export \" + path;",
          "\t\tFile.saveContent(path, [",
          "\t\t\towner,",
          "\t\t\t\"export const #{resource_name}Hotwire = {\",",
          "\t\t\t\"  stream: \" + Json.stringify(#{hooks}.streamName()) + \",\",",
          "\t\t\t\"  target: \" + Json.stringify(#{hooks}.targetSelector()) + \",\",",
          "\t\t\t\"  ready: \" + Json.stringify(#{hooks}.readySelector()),",
          "\t\t\t\"} as const\",",
          "\t\t\t\"\",",
          "\t\t].join(\"\\n\"));",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_test
        [
          "package #{names.package("test_haxe.controllers")};",
          "",
          "import rails.test.ActionCableAssert.assertBroadcasts;",
          "import rails.test.Dsl.*;",
          "import rails.test.ModelTestCase;",
          "import rails.turbo.TurboStreams;",
          "import #{shared_package}.#{contract};",
          "",
          "/**",
          "\tVerifies the generated stream through Rails' native ActionCable helper.",
          "\tController behavior and the assertion share the same typed contract.",
          "**/",
          "@:railsTest(\"#{names.directory("controllers")}/#{resource_name}_hotwire_haxe_test\")",
          "class #{test_class} extends ModelTestCase {",
          "\t@:railsTests",
          "\tstatic function define():Void {",
          "\t\ttest(\"generated Hotwire stream broadcasts\", () -> {",
          "\t\t\tassertBroadcasts(#{contract}.streamName(), 1, () -> {",
          "\t\t\t\tTurboStreams.broadcastRemoveTo(#{contract}.streamName(), #{contract}.streamTarget());",
          "\t\t\t});",
          "\t\t});",
          "\t}",
          "}",
          "",
        ].join("\n")
      end
    end
  end
end

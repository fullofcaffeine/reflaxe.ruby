# frozen_string_literal: true

require_relative "scaffold_resource"
require_relative "test_adapter"

module HXRuby
  module Generators
    # The tests of a scaffold: the model, and a request for each action.
    class ScaffoldTests
      def initialize(resource, adapter:)
        @resource = resource
        @adapter = adapter
      end

      def model_class
        "#{names.ruby_class.delete(":")}#{TestAdapter.class_suffix(@adapter)}"
      end

      def model_ref
        "#{names.package("test_haxe.models")}.#{model_class}"
      end

      def model_path
        "#{names.directory("test_haxe/models")}/#{model_class}.hx"
      end

      def render_model
        required = resource.fields.find(&:required?)
        test = if required
                 ["#{required.label.downcase} is required", ["falsy(#{model}.build({}).valid());"]]
               else
                 ["saves #{resource.a_title}", ["truthy(#{model}.build({}).save());"]]
               end
        render(model_class, "ModelTestCase", "#{names.directory("models")}/#{names.resource}", [test], imports: [resource.model_ref])
      end

      def request_class
        "#{names.namespace.map { |part| Common.camelize(part) }.join}#{names.controller}#{TestAdapter.class_suffix(@adapter)}"
      end

      def request_ref
        "#{names.package("test_haxe.controllers")}.#{request_class}"
      end

      def request_path
        "#{names.directory("test_haxe/controllers")}/#{request_class}.hx"
      end

      def render_request
        required = resource.fields.find(&:required?)
        tests = [pages_test, create_test, (invalid_test(required) if required), update_test, destroy_test].compact
        render(
          request_class, "RequestTestCase", "#{names.directory("controllers")}/#{names.collection}_controller", tests,
          imports: ["routes.Routes", "rails.test.Request.*", (ScaffoldResource::STATUS if status == "Status"), resource.model_ref, *sample_refs],
          helpers: [*samples.map { |row| helper(row.target, row.sample) }, helper(model, "#{model}.createBang({#{sample_values}})")]
        )
      end

      # The references that a new record needs, and that the test cannot create.
      def notices
        required_references.reject(&:sample).map do |row|
          "The generated test does not know the required fields of #{row.target}. Complete create#{model}() in #{request_path}."
        end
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

      def required_references
        resource.fields.reject { |field| field.field.nullable? }.filter_map(&:reference)
      end

      def samples
        required_references.select(&:sample)
      end

      def sample_refs
        samples.flat_map(&:sample_refs)
      end

      def status
        resource.status(sample_refs)
      end

      # A record needs the required fields. The first text field shows the value
      # of the record on its page.
      def sample_values
        used = resource.fields.reject { |field| field.field.nullable? }
        used = resource.fields.select(&:sample).first(1) if used.empty?
        used.filter_map { |field| "#{field.column}: #{field.sample}" if field.sample }.join(", ")
      end

      def pages_test
        paths = { index: resource.path(:index), new: resource.path(:new), show: resource.path(:show), edit: resource.path(:edit) }
        [
          "shows the pages",
          ["var #{record} = create#{model}();", *paths.values.flat_map { |path| ["get(#{path});", "assertResponse(#{status}.ok);"] }],
        ]
      end

      def create_test
        [
          "creates #{resource.a_title}",
          [
            "assertDifference(() -> #{resource.query("count")}(), 1, () -> {",
            "\tpost(#{resource.path(:index)}, {params: params(#{model}, {#{sample_values}})});",
            "});",
            "assertRedirectedTo(#{resource.path(:show).sub("#{record}.id", "#{resource.query("last")}().id")});",
          ],
        ]
      end

      def invalid_test(field)
        [
          "shows why #{resource.a_title} is not saved",
          [
            "assertNoDifference(() -> #{resource.query("count")}(), () -> {",
            "\tpost(#{resource.path(:index)}, {params: params(#{model}, {#{field.column}: \"\"})});",
            "});",
            "assertResponse(#{status}.unprocessableEntity);",
            "assertSelect(\"p\", {text: #{Common.haxe_string(field.required_message)}});",
          ],
        ]
      end

      def update_test
        field = resource.fields.find(&:changed)
        value = field ? "#{field.column}: #{field.changed}" : sample_values
        [
          "updates #{resource.a_title}",
          [
            "var #{record} = create#{model}();",
            "patch(#{resource.path(:show)}, {params: params(#{model}, {#{value}})});",
            "assertRedirectedTo(#{resource.path(:show)});",
            ("equal(#{field.changed}, #{resource.query("find")}(#{record}.id).#{field.column});" if field),
          ].compact,
        ]
      end

      def destroy_test
        [
          "destroys #{resource.a_title}",
          [
            "var #{record} = create#{model}();",
            "assertDifference(() -> #{resource.query("count")}(), -1, () -> delete(#{resource.path(:show)}));",
            "assertRedirectedTo(#{resource.path(:index)});",
          ],
        ]
      end

      def helper(target, value)
        ["\tstatic function create#{target}():#{target} {", "\t\treturn #{value};", "\t}", ""]
      end

      def render(class_name, base, path, tests, imports:, helpers: [])
        all = [*imports, "rails.test.Assert.*", "rails.test.Dsl.*", "rails.test.#{base}"]
        package = "test_haxe.#{File.dirname(path).tr("/", ".")}"
        [
          "package #{package};",
          "",
          *all.compact.uniq.sort.map { |ref| "import #{ref};" },
          "",
          TestAdapter.metadata_line(@adapter),
          "@:railsTest(#{Common.haxe_string("#{path}_haxe_#{TestAdapter.file_suffix(@adapter)}")})",
          "class #{class_name} extends #{base} {",
          *helpers.flatten,
          "\t@:railsTests",
          "\tstatic function define():Void {",
          *tests.flat_map { |name, body| ["\t\ttest(#{Common.haxe_string(name)}, () -> {", *body.map { |line| "\t\t\t#{line}" }, "\t\t});", ""] }[0...-1],
          "\t}",
          "}",
          "",
        ].compact.join("\n")
      end
    end
  end
end

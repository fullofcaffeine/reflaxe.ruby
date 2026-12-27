# frozen_string_literal: true

require_relative "common"
require_relative "scaffold_reference"

module HXRuby
  module Generators
    # One field on the pages of a scaffold: its input, its text, and its values
    # in the generated test. `reference` is set for a `city:references` field.
    class ScaffoldField
      INPUTS = {
        "string" => "text_field",
        "text" => "text_area",
        "integer" => "number_field",
        "bigint" => "number_field",
        "float" => "number_field",
        "decimal" => "number_field",
        "boolean" => "check_box",
        "date" => "date_field",
        "datetime" => "datetime_field",
        "time" => "time_field",
      }.freeze

      attr_reader :field, :reference

      def initialize(field, model:, record:, reference: nil)
        @field = field
        @model = model
        @record = record
        @reference = reference
      end

      # The Haxe field that the form posts.
      def column
        reference ? reference.column : field.name
      end

      def label
        field.column.tr("_", " ").capitalize
      end

      # The value in `<p><strong>City:</strong> ...</p>`.
      def text
        return "${#{@record}.#{field.name}}" unless reference

        value = "${#{@record}.#{field.name}.#{reference.label}}"
        field.nullable? ? "<if ${#{@record}.#{field.name} != null}>#{value}</if>" : value
      end

      # The tag of the input, without its label.
      def input
        name = "name=${#{ref}}"
        if reference
          rows = "options=${#{reference.rows}} value=${#{reference.target}.f.id} label=${#{reference.target}.f.#{reference.label}}"
          return "<select #{name} #{rows} #{field.nullable? ? "include_blank" : "prompt=\"Choose a #{label.downcase}\""} />"
        end
        return "<select #{name} options=${#{field.haxe_type(@model)}}#{" include_blank" if field.nullable?} />" if field.enum?

        step = " step=\"any\"" if %w[float decimal].include?(field.type)
        "<#{INPUTS.fetch(field.type)} #{name}#{step} />"
      end

      # The refs whose messages the form shows. Rails puts the message of a
      # missing record under the association.
      def error_refs
        return [ref] unless reference

        [("#{@model}.a.#{field.name}" unless field.nullable?), (ref if field.unique? || field.nullable?)].compact
      end

      def ref
        "#{@model}.f.#{column}"
      end

      # A check box always posts a value, and a new record can have no other
      # reason to be invalid than a required value that is empty.
      def required?
        !field.nullable? && field.type != "boolean"
      end

      # The message of Rails for an empty required value.
      def required_message
        return "must exist" if reference
        return "is not included in the list" if field.enum?

        "can't be blank"
      end

      # The Haxe value of the column in the generated test, or nil.
      def sample
        return reference.sample && "create#{reference.target}().id" if reference
        return "#{field.haxe_type(@model)}.#{field.enum_constants.first}" if field.enum?

        limited(SampleValue.haxe(field.haxe_type(@model), field.name))
      end

      # Another value than `sample` that a test can compare, or nil.
      def changed
        case field.haxe_type(@model)
        when "String" then field.enum? ? nil : limited(Common.haxe_string("New #{label.downcase}"))
        when "Int" then reference ? nil : "2"
        end
      end

      private

      def limited(value)
        field.limit && value&.start_with?("\"") ? Common.haxe_string(value[1...-1][0, field.limit].strip) : value
      end
    end

    # The names of a scaffold and the fields on its pages.
    class ScaffoldResource
      STATUS = "rails.action_controller.Status"
      # The view of a model with one of these names has another name.
      VIEW_NAMES = %w[Index Show New Edit Form].freeze

      attr_reader :names, :routes, :fields

      def initialize(names, fields, routes:, root:, model_dirs:, model_source:, rails_views: false)
        @names = names
        @rails_views = rails_views
        @routes = routes
        shown = fields.reject { |field| field.json? || field.polymorphic? }
        @left_out = fields - shown
        @fields = shown.map do |field|
          reference = ScaffoldReference.new(field, root: root, directories: model_dirs, model: names.model, own: model_source) if field.reference?
          ScaffoldField.new(field, model: names.model, record: record, reference: reference)
        end
      end

      def model
        names.model
      end

      def record
        @record ||= Common.haxe_identifier(Common.haxe_method_name(names.resource))
      end

      def records
        name = Common.haxe_identifier(Common.haxe_method_name(names.collection))
        name == record ? "all#{model}" : name
      end

      # `an order item`
      def a_title
        "#{title.match?(/\A[aeio]/) ? "an" : "a"} #{title}"
      end

      # `order item` and `order items`
      def title
        names.resource.tr("_", " ")
      end

      def titles
        names.collection.tr("_", " ")
      end

      def references
        fields.filter_map(&:reference)
      end

      def model_ref
        routes.model_ref
      end

      # `Trip.count`. A column with the name of the function hides it on the
      # class, and then the call goes through `Trip.all()`.
      def query(function)
        fields.any? { |field| [field.column, field.field.name].include?(function) } ? "#{model}.all().#{function}" : "#{model}.#{function}"
      end

      def views_package
        "#{names.package("views")}.#{names.collection}"
      end

      def views_dir
        File.join(names.directory("src_haxe/views"), names.collection)
      end

      def record_view
        VIEW_NAMES.include?(model) ? "#{model}RecordView" : "#{model}View"
      end

      def record_template
        VIEW_NAMES.include?(model) ? "_#{names.resource}_record" : "_#{names.resource}"
      end

      # `controllers/admin/categories/_form`, or with `--rails-views` the path
      # that Rails looks up: `admin/categories/_form`.
      def template(name)
        [*(@rails_views ? names.namespace : names.directory("controllers")), names.collection, name].join("/")
      end

      def templates
        ["index", "show", "new", "edit", "_form", record_template].map { |name| template(name) }
      end

      # The row of `--hotwire` is at the path that Rails looks up. With
      # `--rails-views` the record has that path, so the row gets its own name.
      def row_template
        [*names.namespace, names.collection, "_#{names.resource}#{"_row" if @rails_views}"].join("/")
      end

      # `Routes.categoryPath(category.id)`
      def path(action)
        "Routes.#{routes.helper(action)}(#{"#{record}.id" if %i[show edit].include?(action)})"
      end

      # `Status`, or the full name when an imported model has that name.
      def status(refs = [])
        [model_ref, *references.map(&:ref), *refs].any? { |ref| ref.end_with?(".Status") } ? STATUS : "Status"
      end

      # A text area would save the JSON text as one string and not as an object,
      # and nothing would check it against the typedef. So the form has no input,
      # and its source says why.
      def json_input_comments
        @left_out.select(&:json?).flat_map do |field|
          name = "#{names.resource_key}[#{field.column}][note]"
          [
            "// No input for `#{field.name}`, because #{field.haxe_type(model)} has no keys yet. After you",
            "// declare them, add an input for each one, such as",
            "// `<input name=#{Common.haxe_string(name)} />`.",
          ]
        end
      end

      # The fields that the pages cannot show, with the reason.
      def left_out_notices
        @left_out.map do |field|
          reason = field.json? ? "Declare its keys in #{field.haxe_type(model)} first" : "The generator does not know its target models"
          "The pages leave out #{field.name}. #{reason}, then add its input to #{File.join(views_dir, "FormView.hx")} and its key to the permit list of #{names.controller}."
        end
      end
    end
  end
end

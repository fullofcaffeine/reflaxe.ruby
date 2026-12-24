# frozen_string_literal: true

require_relative "common"
require_relative "field"
require_relative "inflections"

module HXRuby
  module Generators
    # The Haxe source of a model that a scaffold refers to. The generators have
    # no Haxe parser, so this reads only the plain `public var` columns that they
    # write themselves.
    class ModelSource
      COLUMN = /((?:@:\w+(?:\((?:[^()]|\([^()]*\))*\))?\s*)+)public var (\w+)\s*:\s*([^;]+);/
      LABELS = %w[name title label].freeze
      # Rails fills these columns.
      GENERATED = %w[id createdAt updatedAt].freeze

      Column = Struct.new(:name, :type, :metadata, keyword_init: true) do
        def required?
          !type.start_with?("Null<") && !metadata.include?("defaultValue") && !GENERATED.include?(name)
        end
      end

      def initialize(text)
        @text = text
      end

      def columns
        @columns ||= @text.scan(COLUMN).filter_map do |metadata, name, type|
          Column.new(name: name, type: type.strip, metadata: metadata) if metadata.include?("@:railsColumn")
        end
      end

      def id?
        columns.any? { |column| column.name == "id" }
      end

      # The column that names a record for a person, or nil.
      def label
        texts = columns.select { |column| ["String", "Null<String>"].include?(column.type) }.map(&:name)
        LABELS.find { |name| texts.include?(name) } || texts.first
      end

      # The class that `cityId` points at, or nil.
      def target_of(column)
        @text[/@:belongsTo\(\{[^)]*foreignKey:\s*"#{Regexp.escape(column.name)}"[^)]*\}\)\s*public var \w+\s*:\s*rails\.ActiveRecord\.BelongsTo<([\w.]+)>/, 1]
      end

      # The first value of an `enum abstract` in the same file, such as `TripStatus.Draft`.
      def enum_value(type)
        value = @text[/enum abstract #{Regexp.escape(type)}\(String\)[^{]*\{\s*(?:final|var) (\w+)/, 1]
        value && "#{type}.#{value}"
      end
    end

    # One `city:references` field on the pages of a scaffold.
    class ScaffoldReference
      attr_reader :field

      # `directories` are the places of the target class, first the one of the
      # model. `own` is the source of the model, which can refer to itself.
      def initialize(field, root:, directories:, model:, own:)
        @field = field
        @root = root
        @directories = directories
        path = field.target == model ? nil : Field.target_source(field, root, directories)
        @source = ModelSource.new(path ? File.read(path) : (own if field.target == model).to_s)
        @package = package_at(path || File.join(root, directories.first, "x"))
      end

      # `city`, the association.
      def name
        field.name
      end

      def column
        "#{name}Id"
      end

      # `City`
      def target
        field.target
      end

      def ref
        "#{@package}.#{target}"
      end

      # `cities`, the rows of the select.
      def rows
        Common.haxe_method_name(Inflections.pluralize(Common.file_name(target)))
      end

      def label
        @source.label || "id"
      end

      def id?
        @source.columns.empty? || @source.id?
      end

      # The rows in the order of their label. A column `order` hides the
      # function on the class.
      def query
        owner = @source.columns.any? { |column| column.name == "order" } ? "#{target}.all()" : target
        "#{owner}.order(#{target}.f.#{label}.asc()).toArray()"
      end

      # `City.createBang({name: "My name"})` for a test, or nil when the scaffold
      # cannot know a value.
      def sample
        create(target, @source, 3)
      end

      # The classes that `sample` names.
      def sample_refs
        sample
        @sample_refs
      end

      private

      def create(model, source, depth)
        @sample_refs ||= []
        @sample_refs |= ["#{@package}.#{model}"]
        return nil if source.columns.empty? || depth.zero?

        values = source.columns.select(&:required?).map do |column|
          value = sample_value(column, source, depth)
          return nil unless value

          "#{column.name}: #{value}"
        end
        "#{model}.createBang({#{values.join(", ")}})"
      end

      def sample_value(column, source, depth)
        parent = source.target_of(column)
        if parent
          path = @directories.map { |directory| File.join(@root, directory, "#{parent}.hx") }.find { |candidate| File.file?(candidate) }
          created = path && create(parent, ModelSource.new(File.read(path)), depth - 1)
          return created && "#{created}.id"
        end

        SampleValue.haxe(column.type.sub(/\Anull</i, "").delete_suffix(">"), column.name)
      end

      def package_at(path)
        File.dirname(path).delete_prefix("#{File.join(@root, "src_haxe")}/").tr("/", ".")
      end
    end

    # The values of a generated test. `first` and `second` differ.
    module SampleValue
      TIME = "rails.active_support.RailsTime.current()"

      module_function

      # A Haxe expression for a column of the type, or nil.
      def haxe(type, name)
        case type
        when "String" then Common.haxe_string("My #{Common.file_name(name).tr("_", " ")}")
        when "Int" then "1"
        when "Float" then "1.5"
        when "Bool" then "true"
        when "ruby.Date", "Date" then "ruby.Date.today()"
        when "rails.active_support.TimeWithZone", "TimeWithZone" then TIME
        end
      end
    end
  end
end

# frozen_string_literal: true

require_relative "common"

module HXRuby
  module Generators
    # One `name:type` argument of a generator, such as `price:decimal{10,2}!:index`.
    #
    # Every generator that takes a field reads it here, so one spelling gives the
    # same Haxe type, column metadata, and migration column everywhere. `parse`
    # stops on a field that has no correct Haxe source. A generator parses all
    # fields before it writes its first file.
    #
    # Two spellings are accepted:
    #
    # - Rails: `title:string`. The column accepts NULL, and `!` after the type
    #   gives NOT NULL. `:index` and `:uniq` add an index.
    # - Haxe: `title:String` is NOT NULL and `title:Null<String>` accepts NULL,
    #   because that is what the type means in the generated model.
    class Field
      PATTERN = /\A(?<name>[^:]*)(?::(?<type>[^:{!]*(?:\{[^}]*\})?)(?<required>!?)(?<modifiers>(?::[^:]*)*))?\z/
      NAME_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*\z/
      INDEX_MODIFIERS = %w[index].freeze
      UNIQUE_MODIFIERS = %w[uniq unique].freeze
      # The typed field of the primary key, which `create_table` makes.
      ID_LINE = "\t@:railsColumn({primaryKey: true}) public var id:Int;"
      ENUM_VALUE = /\A[a-z][a-z0-9_]*\z/

      # `haxe` is the type of the value that ActiveRecord returns. A `date` column
      # gives a Ruby `Date`, and `datetime` and `time` columns give a
      # `TimeWithZone`. None of them is the `Date` of the Haxe standard library.
      # `db_type` is false when the compiler derives the column type from `haxe`.
      Type = Struct.new(:haxe, :db_type, :column, :option, keyword_init: true)
      TYPES = {
        "string" => Type.new(haxe: "String", db_type: false, column: "StringColumn", option: :limit),
        "text" => Type.new(haxe: "String", db_type: true, column: "TextColumn", option: :limit),
        "integer" => Type.new(haxe: "Int", db_type: false, column: "IntegerColumn", option: :limit),
        "bigint" => Type.new(haxe: "Int", db_type: true, column: "IntegerColumn"),
        "float" => Type.new(haxe: "Float", db_type: false, column: "FloatColumn"),
        "decimal" => Type.new(haxe: "Float", db_type: true, column: "DecimalColumn", option: :precision),
        "boolean" => Type.new(haxe: "Bool", db_type: false, column: "BooleanColumn"),
        "date" => Type.new(haxe: "ruby.Date", db_type: true, column: "DateColumn"),
        "datetime" => Type.new(haxe: "rails.active_support.TimeWithZone", db_type: true, column: "DateTimeColumn"),
        "time" => Type.new(haxe: "rails.active_support.TimeWithZone", db_type: true, column: "TimeColumn"),
        # The value is what the JSON text holds: see `json_typedef`.
        "json" => Type.new(haxe: nil, db_type: true, column: "JsonColumn"),
        "jsonb" => Type.new(haxe: nil, db_type: true, column: "JsonbColumn"),
        "references" => Type.new(haxe: "Int", option: :polymorphic),
        # One of a list of texts: see `enum_type`.
        "enum" => Type.new(haxe: nil, db_type: false, column: "StringColumn", option: :constants),
      }.freeze
      # Other names that Rails and earlier releases of the generators accept.
      ALIASES = { "belongs_to" => "references", "timestamp" => "datetime", "int" => "integer", "bool" => "boolean" }.freeze
      HAXE_TYPES = {
        "String" => "string",
        "Int" => "integer",
        "Float" => "float",
        "Bool" => "boolean",
        "Date" => "date",
        "Dynamic" => "json",
        "ruby.Date" => "date",
        "rails.active_support.TimeWithZone" => "datetime",
      }.freeze
      # Spellings from other tools. Each gets the accepted name as the suggestion.
      SUGGESTIONS = {
        "varchar" => "string",
        "char" => "string",
        "number" => "integer",
        "long" => "bigint",
        "double" => "float",
        "money" => "decimal{10,2}",
        "array" => "json",
        "object" => "json",
        "hash" => "json",
      }.freeze
      # Rails generators know these types, but they are not one column with one value.
      UNSUPPORTED = {
        "attachment" => "Add `@:hasOneAttached public var NAME:rails.ActiveStorage.One<YourModel>;` to the generated model.",
        "attachments" => "Add `@:hasManyAttached public var NAME:rails.ActiveStorage.Many<YourModel>;` to the generated model.",
      }.freeze
      # Members of `rails.active_record.Base` and statics of the model that the
      # generated code calls. A field with the same name hides them.
      MODEL_MEMBERS = %w[f a all create where railsParamKey save valid persisted].freeze
      # Ruby keywords that are Haxe names. The compiler writes `end_` for `end`, so
      # the column would not have the name that the user gave.
      RUBY_KEYWORDS = %w[alias and begin def elsif end ensure module next nil not or redo rescue retry self then undef unless until when yield].freeze

      attr_reader :name, :column, :type, :values, :limit, :precision, :scale, :nullable, :index, :unique, :polymorphic
      alias_method :nullable?, :nullable
      alias_method :index?, :index
      alias_method :unique?, :unique
      alias_method :polymorphic?, :polymorphic

      class << self
        def parse_all(entries)
          fields = entries.map { |entry| parse(entry) }
          reject_repeated_columns!(fields)
          fields
        end

        # Splits `title:string,price:decimal{10,2}`. A comma inside braces or
        # angle brackets belongs to the type.
        def split_list(value)
          value.to_s.scan(/(?:\{[^}]*\}|<[^>]*>+|[^,])+/).map(&:strip).reject(&:empty?)
        end

        # The column that the compiler derives from the Haxe field `name`. It must
        # stay equal to `RubyNaming.toSnakeCase`, or the model reads another column
        # than the one that the generated migration makes.
        def column_name(name)
          name.gsub(/(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])/, "_").downcase.squeeze("_").gsub(/\A_+|_+\z/, "")
        end

        def parse(entry)
          text = entry.to_s.strip
          match = PATTERN.match(text)
          raise Error, "Invalid field #{text.inspect}. Write name:type, for example title:string, title:string!, or title:string:index." unless match && match[:name] != ""

          name = match[:name]
          type = match[:type].to_s
          modifiers = match[:modifiers].to_s.split(":").reject(&:empty?)
          # Rails reads `title:index` as a string with an index.
          if modifiers.empty? && (INDEX_MODIFIERS + UNIQUE_MODIFIERS).include?(type)
            modifiers = [type]
            type = ""
          end
          check_name!(name)
          check_modifiers!(text, modifiers)
          new(name, type.empty? ? "string" : type, required: match[:required] == "!", modifiers: modifiers)
        end

        # Checks the names that a generated model cannot have. A migration alone
        # can use them, because another table can have such a column.
        def reject_model_names!(fields, timestamps:)
          name = (fields.map(&:name) & MODEL_MEMBERS).first
          raise Error, "The field name #{name.inspect} is a member of every RailsHx model. Use another name, for example #{"#{name}_value".inspect}." if name

          reject_generated_columns!(fields, timestamps: timestamps)
        end

        # Rails adds `id` to each new table, and `t.timestamps` adds the other two.
        # A field with the same column makes the migration fail.
        def reject_generated_columns!(fields, timestamps:)
          generated = timestamps ? %w[id created_at updated_at] : %w[id]
          field = fields.find { |candidate| (candidate.columns & generated).any? }
          raise Error, "Rails adds the column #{field.column.inspect} to the new table. Remove the field #{field.name}." if field
        end

        # The typed fields of the two columns that `t.timestamps` makes.
        def timestamp_lines
          %w[createdAt updatedAt].flat_map do |name|
            ["\t@:railsColumn({nullable: false, dbType: \"datetime\"})", "\tpublic var #{name}:rails.active_support.TimeWithZone;", ""]
          end[0...-1]
        end

        # The Haxe type of a `name:Type` local of a view. A local has any Haxe
        # type, so only the Rails spellings have a mapping here.
        def local_type(name, type)
          key = ALIASES.fetch(type, type)
          return TYPES.fetch(key).haxe if key != "references" && TYPES[key]&.haxe

          wrong = type.scan(/[A-Za-z_][A-Za-z0-9_.]*/).find { |path| !path.split(".").last.match?(/\A[A-Z]/) }
          return type unless wrong

          raise Error, "Local #{name.inspect} has the type #{type.inspect}, which is not a Haxe type. Write a Haxe type such as String, Int, Array<models.Todo>, or one of string, text, integer, float, decimal, boolean, date, datetime, time.#{suggestion(wrong)}"
        end

        # A model does not compile when the class of a reference is missing. The
        # generators cannot know its fields, so they say what to create.
        # `directories` are the places where Haxe looks for the class, first the
        # package of the model and then its parents.
        def missing_target_notices(fields, root, directories, package, own_model:)
          fields.select { |field| field.reference? && !field.polymorphic? && field.target != own_model }.filter_map do |field|
            next if target_source(field, root, directories)

            "#{package}.#{field.target} does not exist yet, and #{own_model} needs it for #{field.name}. Create it before you compile: bin/rails generate hxruby:model #{field.target} ..."
          end
        end

        def target_source(field, root, directories)
          directories.map { |directory| File.join(root, directory, "#{field.target}.hx") }.find { |path| File.file?(path) }
        end

        def unknown_type!(name, type)
          hint = UNSUPPORTED[type]
          raise Error, "Field #{name.inspect} has the type #{type.inspect}, which is not one column. #{hint.gsub("NAME", name)}" if hint

          raise Error, "Field #{name.inspect} has the unknown type #{type.inspect}.#{suggestion(type)} " \
            "Accepted types: #{(TYPES.keys + ["belongs_to"]).join(", ")}. " \
            "With options: string{40}, 'decimal{10,2}', 'enum{draft,published}', references{polymorphic}. " \
            "Haxe types: #{HAXE_TYPES.keys.first(5).join(", ")}, and Null<...> of them. " \
            "For another Haxe type, use the type of the column and change the generated model."
        end

        private

        def suggestion(type)
          bare = type.sub(/\{.*\z/m, "").delete_prefix("Null<").delete_suffix(">")
          return " Write the values in braces and in quotes: 'status:enum{draft,published}'." if bare.match?(/\Aenum/i)

          digits = bare.match(/\Adecimal([0-9]+)\z/i)
          return " Your shell expanded the braces of decimal{...}. Put the argument in quotes: 'price:decimal{10,2}'." if digits

          names = TYPES.keys + ALIASES.keys + HAXE_TYPES.keys
          found = SUGGESTIONS[bare.downcase] ||
            names.find { |name| name.casecmp?(bare) } ||
            (defined?(DidYouMean::SpellChecker) && DidYouMean::SpellChecker.new(dictionary: names).correct(bare).first)
          found ? " Did you mean #{found}?" : ""
        end

        def check_name!(name)
          raise Error, "Invalid field name #{name.inspect}. Use letters, digits, and _, and start with a letter." unless name.match?(NAME_PATTERN)
          raise Error, "The field name #{name.inspect} is a Ruby keyword, so the column would get the name #{"#{name}_".inspect}. Use another name, for example #{"#{name}_value".inspect}." if RUBY_KEYWORDS.include?(name)
          # A changed name would give the model another column than the migration.
          raise Error, "The field name #{name.inspect} is a Haxe keyword, so a Haxe model cannot have it. Use another name, for example #{"#{name}_value".inspect}." if Common.haxe_keywords.include?(name)
        end

        def check_modifiers!(entry, modifiers)
          known = INDEX_MODIFIERS + UNIQUE_MODIFIERS
          wrong = modifiers.find { |modifier| !known.include?(modifier) }
          raise Error, "Field #{entry.inspect} has the unknown option #{wrong.inspect}. Write index or uniq." if wrong
        end

        def reject_repeated_columns!(fields)
          fields.flat_map { |field| field.columns.map { |column| [column, field.name] } }.group_by(&:first).each do |column, owners|
            next if owners.length == 1

            raise Error, "The column #{column.inspect} is in more than one field: #{owners.map(&:last).join(", ")}. Keep one of them."
          end
        end
      end

      def initialize(name, type, required:, modifiers:)
        @name = name
        @column = Field.column_name(name)
        @nullable = !required
        @unique = modifiers.any? { |modifier| UNIQUE_MODIFIERS.include?(modifier) }
        @index = @unique || modifiers.any? { |modifier| INDEX_MODIFIERS.include?(modifier) }
        @polymorphic = false
        read_type(type)
      end

      def reference?
        type == "references"
      end

      # The names of the database columns.
      def columns
        return [column] unless reference?

        polymorphic? ? ["#{column}_id", "#{column}_type"] : ["#{column}_id"]
      end

      # The names of the Haxe fields that hold these columns.
      def haxe_columns
        return [name] unless reference?

        polymorphic? ? ["#{name}Id", "#{name}Type"] : ["#{name}Id"]
      end

      def json?
        type.start_with?("json")
      end

      def enum?
        type == "enum"
      end

      # `InReview` for the value `in_review`.
      def enum_constants
        values.map { |value| Common.camelize(value) }
      end

      # The Haxe type of the column itself, without `Null<...>`. `model` names the
      # typedef of a JSON column and the type of an enum.
      def haxe_type(model)
        TYPES.fetch(type).haxe || "#{model}#{target}"
      end

      # The typedef of a JSON column. The generator does not know the shape of the
      # value. An empty typedef accepts each JSON object, and Haxe rejects the read
      # of a field until someone declares it. `Dynamic` would accept a wrong name.
      def json_typedef(model)
        return [] unless json?

        [
          "",
          "/**",
          "\tThe value of the JSON column `#{column}`.",
          "\tReview: declare its fields here, for example `var ?note:String;`.",
          "**/",
          "typedef #{haxe_type(model)} = {}",
        ]
      end

      # The types that the model file declares after the model.
      def declared_types(model)
        enum? ? enum_type(model) : json_typedef(model)
      end

      # The type of an enum column. `@:railsEnum` reads the values from it.
      def enum_type(model)
        [
          "",
          "enum abstract #{haxe_type(model)}(String) {",
          *values.zip(enum_constants).map { |value, constant| "\tvar #{constant} = #{Common.haxe_string(value)};" },
          "}",
        ]
      end

      # The Haxe type of the model field.
      def field_type(base)
        nullable? ? "Null<#{base}>" : base
      end

      # The class that a reference points at, or the interface of its targets.
      def target
        name.split("_").reject(&:empty?).map { |part| part[0].upcase + part[1..] }.join
      end

      # The `@:railsColumn` options of the column, without `nullable`.
      def column_metadata
        definition = TYPES.fetch(type)
        options = []
        options << "dbType: #{Common.haxe_string(type)}" if definition.db_type
        options << "precision: #{precision}" << "scale: #{scale}" if precision
        options << "index: true" if index?
        options << "unique: true" if unique?
        options
      end

      # The `MigrationColumn` value of the column.
      def migration_column
        options = []
        options << "nullable: false" unless nullable?
        options << "limit: #{limit}" if limit
        options << "precision: #{precision}" << "scale: #{scale}" if precision
        "#{TYPES.fetch(type).column}({#{options.join(", ")}})"
      end

      # The `ReferenceOptions` of a reference. `target_table` is the table of the
      # target when Rails derives another one from the name of the reference.
      def migration_reference(target_table = nil)
        options = []
        options << "nullable: false" unless nullable?
        # A polymorphic reference has no single target table, so it has no foreign key.
        options << (polymorphic? ? "polymorphic: true" : "foreignKey: true")
        options << "foreignKeyToTable: #{Common.haxe_string(target_table)}" if target_table && !polymorphic?
        # `t.references` makes an ordinary index without this option.
        options << "indexUnique: true" if unique?
        "{#{options.join(", ")}}"
      end

      def migration_index
        unique? ? "{unique: true}" : "{}"
      end

      # The lines of the fields that `model` needs, without the indentation.
      # Without `explicit_nullable`, only the Haxe type says that the column is
      # NOT NULL.
      def model_lines(model, explicit_nullable: true)
        return reference_lines(explicit_nullable) if reference?

        [
          ("@:railsEnum({validate: true})" if enum?),
          "@:railsColumn#{metadata_text(column_metadata, explicit_nullable)}",
          "public var #{name}:#{field_type(haxe_type(model))};",
        ].compact
      end

      # The interface that each target model of a polymorphic reference implements.
      def target_interface_source(package)
        [
          "package #{package};",
          "",
          "/**",
          "\tThe models that `#{name}` can point at. Add `implements #{target}` to each of",
          "\tthem, and declare here the members that they share.",
          "**/",
          "@:rubyNoEmit",
          "interface #{target} {}",
          "",
        ].join("\n")
      end

      private

      def read_type(text)
        written = text
        # `Null<T>` is the Haxe spelling of a column that accepts NULL.
        if (inner = text[/\ANull<(.+)>\z/, 1])
          raise Error, "Field #{name.inspect} has the type #{written}! that accepts NULL and is required. Write #{inner}." unless nullable?

          text = inner
          Field.unknown_type!(name, written) unless HAXE_TYPES.key?(text)
        elsif HAXE_TYPES.key?(text)
          @nullable = false
        end
        base, options = text.match(/\A([^{]*)(?:\{([^}]*)\})?\z/)&.captures
        @type = HAXE_TYPES[base] || ALIASES[base] || base
        Field.unknown_type!(name, written) unless @type && TYPES.key?(@type)
        # The model has no 64-bit constructor in a migration: a limit of 8 bytes makes the bigint column.
        @limit = 8 if @type == "bigint"
        read_options(written, options) if options
        Field.unknown_type!(name, written) if enum? && values.nil?
      end

      def read_options(written, options)
        case TYPES.fetch(type).option
        when :limit
          return @limit = options.to_i if options.match?(/\A[1-9][0-9]*\z/)
        when :precision
          if (match = options.match(/\A([1-9][0-9]*)[,.-]([0-9]+)\z/))
            @precision = match[1].to_i
            @scale = match[2].to_i
            return if @scale <= @precision
          end
        when :polymorphic
          return @polymorphic = true if options == "polymorphic"
        when :constants
          @values = options.split(/[,|]/).map(&:strip)
          return if @values.any? && @values.uniq == @values && @values.all? { |value| value.match?(ENUM_VALUE) }
        end
        raise Error, "Field #{name.inspect} has the type #{written.inspect} with options that a RailsHx generator cannot write. " \
          "Accepted options: string{40}, text{65535}, integer{4}, 'decimal{10,2}', 'enum{draft,published}', references{polymorphic}. " \
          "Add other options to the generated migration."
      end

      def reference_lines(explicit_nullable)
        options = unique? ? ["index: true", "unique: true"] : []
        columns = [
          "@:railsColumn#{metadata_text(options, explicit_nullable)}",
          "public var #{name}Id:#{field_type("Int")};",
        ]
        if polymorphic?
          columns += [
            "",
            "@:railsColumn#{metadata_text([], explicit_nullable)}",
            "public var #{name}Type:#{field_type("String")};",
          ]
        end
        association = ["foreignKey: #{Common.haxe_string("#{name}Id")}", "optional: #{nullable?}"]
        association.unshift("polymorphic: true") if polymorphic?
        columns + [
          "",
          "@:belongsTo({#{association.join(", ")}})",
          "public var #{name}:rails.ActiveRecord.BelongsTo<#{target}>;",
        ]
      end

      def metadata_text(options, explicit_nullable)
        options = ["nullable: false"] + options if explicit_nullable && !nullable?
        options.empty? ? "" : "({#{options.join(", ")}})"
      end
    end
  end
end

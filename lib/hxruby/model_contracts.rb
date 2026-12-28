# frozen_string_literal: true

require "json"

module HXRuby
  # Compares the `extern` models of the Haxe code with the models of the running
  # app, for `rake hxruby:models`.
  #
  # Why: Haxe trusts such a contract, because Ruby owns the model. A renamed
  # association or a dropped column still compiles, and fails in Rails.
  #
  # How: the compiler writes `.railshx/models.haxe.json`. This class asks Rails
  # for the same facts (`reflect_on_association`, `columns_hash`), so it sees
  # what a concern, a loop or a gem declares. It changes no file.
  #
  # Boundary: it compares what the contract names. The type of a column and the
  # methods of a model are not compared. What only Ruby has is a note.
  class ModelContracts
    PATH = ".railshx/models.haxe.json"
    OPTIONS = %w[foreign_key primary_key as through].freeze
    MANY = %w[has_many has_and_belongs_to_many].freeze

    attr_reader :problems, :notes

    # Runs in the process of the app (`rails runner`). Returns the exit status.
    def self.report(path, strict: false, out: $stdout)
      models = JSON.parse(File.read(path)).fetch("models")
      found = new(models)
      found.notes.each { |text| out.puts "[hxruby:models] note: #{text}" }
      found.problems.each { |text| out.puts "[hxruby:models] #{text}" }
      count = found.problems.length
      if count.zero?
        out.puts "[hxruby:models] OK: #{models.map { |model| model["ruby"] }.join(", ")}"
      else
        out.puts "[hxruby:models] #{count} #{count == 1 ? "problem" : "problems"}"
      end
      strict && count.positive? ? 1 : 0
    end

    def initialize(models)
      @problems = []
      @notes = []
      models.each { |contract| check(contract) }
    end

    private

    def check(contract)
      name = contract.fetch("ruby")
      model = name.safe_constantize
      return problems << "#{name}: the app has no such class" if model.nil?
      return problems << "#{name}: the class is not an ActiveRecord model" unless model.respond_to?(:reflect_on_association)

      check_columns(name, model, contract)
      check_associations(name, model, contract)
    end

    def check_columns(name, model, contract)
      table = contract.fetch("table")
      problems << "#{name}: the table is #{model.table_name}, and Haxe has #{table}" if model.table_name != table
      return problems << "#{name}: the database has no table #{model.table_name}. Run the migrations first" unless model.table_exists?

      columns = contract.fetch("columns")
      columns.each { |column| check_column(name, model, column) }
      # A contract without columns describes none of them on purpose.
      return if columns.empty?

      note_missing(name, "columns", model.columns_hash.keys - columns.map { |column| column["name"] })
    rescue ActiveRecord::ActiveRecordError => error
      problems << "#{name}: the columns cannot be read: #{error.message.lines.first.to_s.strip}"
    end

    def check_column(name, model, column)
      attribute = column.fetch("name")
      found = model.columns_hash[model.attribute_aliases.fetch(attribute, attribute)]
      if found.nil?
        # `attribute :total, :integer` has no column, and Rails reads it like one.
        problems << "#{name}.#{attribute}: the table has no such column" unless model.attribute_types.key?(attribute)
      elsif found.null && !column.fetch("nullable")
        problems << "#{name}.#{attribute}: the column can be NULL, and the Haxe type is not Null<...>"
      end
    end

    def check_associations(name, model, contract)
      associations = contract.fetch("associations")
      associations.each do |association|
        label = "#{name}.#{association.fetch("name")}"
        if association.fetch("macro").end_with?("attached")
          check_attachment(label, model, association)
        else
          check_association(label, model, association)
        end
      end
      # The storage associations of an attachment (`avatar_attachment`) are private to Rails.
      own = model.reflect_on_all_associations.reject { |found| found.name.end_with?("_attachment", "_attachments", "_blob", "_blobs") }
      note_missing(name, "associations", own.map { |found| found.name.to_s } - associations.map { |found| found["name"] })
    end

    def check_attachment(label, model, association)
      found = model.reflect_on_attachment(association["name"]) if model.respond_to?(:reflect_on_attachment)
      return problems << "#{label}: the model has no such attachment" if found.nil?

      compare(label, "attachment", found.macro.to_s, association["macro"])
    end

    def check_association(label, model, association)
      found = model.reflect_on_association(association["name"])
      return problems << "#{label}: the model has no such association" if found.nil?

      # Both give a relation, so the Haxe type is right for each.
      same_macro = MANY.include?(found.macro.to_s) && association["macro"] == "has_many"
      return unless same_macro || compare(label, "association", found.macro.to_s, association["macro"])

      if found.macro == :belongs_to && optional?(model, found) && !association["nullable"]
        problems << "#{label}: the association is optional, and the Haxe type is not Null<...>. Add {optional: true}"
      end
      check_target(label, found, association)
      OPTIONS.each do |option|
        compare(label, option, option_value(found, option), association[option]) if association.key?(option)
      end
    end

    def optional?(model, found)
      return found.options[:optional] if found.options.key?(:optional)
      return !found.options[:required] if found.options.key?(:required)

      !model.belongs_to_required_by_default
    end

    def check_target(label, found, association)
      polymorphic = found.polymorphic? ? true : false
      return compare(label, "polymorphic", polymorphic, association["polymorphic"] || false) if polymorphic || association["polymorphic"]

      target = association["class"]&.safe_constantize
      return if target.nil? || found.klass <= target

      compare(label, "class", found.klass.name, association["class"])
    rescue NameError => error
      problems << "#{label}: Rails cannot find the class of the association: #{error.message.lines.first.to_s.strip}"
    end

    def option_value(found, option)
      case option
      when "foreign_key" then found.foreign_key.to_s
      when "primary_key" then (found.macro == :belongs_to ? found.association_primary_key : found.active_record_primary_key).to_s
      else found.options[option.to_sym].to_s
      end
    end

    def compare(label, what, ruby, haxe)
      return true if ruby == haxe

      problems << "#{label}: the #{what} is #{ruby.to_s.empty? ? "not set" : ruby}, and Haxe has #{haxe}"
      false
    end

    def note_missing(name, what, names)
      notes << "#{name}: Haxe does not name these #{what}: #{names.join(", ")}" unless names.empty?
    end
  end
end

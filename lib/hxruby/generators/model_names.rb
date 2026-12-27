# frozen_string_literal: true

require_relative "common"
require_relative "inflections"

module HXRuby
  module Generators
    # The names that the generators derive from one model name, as Rails does:
    # `Category` gives the table `categories` and `CategoriesController`, and
    # `Admin::Category` gives `models.admin.Category` and `admin_categories`.
    #
    # Releases before this class added an `s` to each name. An app keeps what it
    # has:
    #
    # - The table of a model source that exists is the one in its `@:railsModel`.
    # - When `CreateCategorys` or `CategorysController` exists, a new run writes
    #   those files again and does not add a second set.
    class ModelNames
      TABLE_METADATA = /@:railsModel\(\s*["']([^"']+)["']\s*\)/

      class << self
        # The Haxe packages and the class name of `Admin::Category` or `admin/category`.
        def split_namespace(raw)
          *namespace, name = raw.to_s.split(%r{::|/})
          [namespace.map { |part| Common.file_name(part) }, Common.camelize(name.to_s.tr("- ", "_"))]
        end

        # A namespace is a Haxe package and a directory, so `..` and other text
        # stop here. `name` is only for the message.
        def check_namespace!(namespace, name)
          wrong = namespace.find { |part| !part.match?(/\A[a-z][a-z0-9_]*\z/) || Common.haxe_keywords.include?(part) }
          raise Error, "The namespace #{wrong.inspect} of #{name} cannot be a Haxe package. Use another name." if wrong
        end

        # The table in the source of a Haxe model, or nil.
        def table_of(path)
          File.file?(path) ? File.read(path)[TABLE_METADATA, 1] : nil
        end

        # `Category` for `Categories`, or nil when the name is not a plural or
        # the app has a model source with it.
        def singular_of_plural(raw, root:, models_dir:)
          namespace, model = split_namespace(raw)
          return nil if File.file?(File.join(root, models_dir, *namespace, "#{model}.hx"))

          name = Common.file_name(model)
          singular = Inflections.singularize(name)
          return nil if singular == name || Inflections.pluralize(name) != name

          [*namespace, singular].map { |part| Common.camelize(part) }.join("::")
        end

        # `OrderItems` for `OrderItem`, `People` for `Person`. The rules get the
        # name in snake case, and an acronym keeps its letters: `APIKeys`.
        def pluralize_class(name)
          words = Common.file_name(name).split("_")
          plural = Inflections.pluralize(words.join("_")).split("_")
          return plural.map(&:capitalize).join unless plural.length == words.length && plural[0...-1] == words[0...-1]
          return name + plural.last.delete_prefix(words.last) if plural.last.start_with?(words.last)

          name[0...-words.last.length] + plural.last.capitalize
        end
      end

      attr_reader :model, :namespace, :table, :plural

      # `root` is the app. The directories hold the sources of an earlier run.
      def initialize(raw, root:, models_dir: "src_haxe/models", migrations_dir: "src_haxe/migrations", controllers_dir: "src_haxe/controllers")
        @namespace, @model = self.class.split_namespace(raw)
        validate!
        first_release = @model.end_with?("s") ? @model : "#{@model}s"
        earlier = [
          File.join(migrations_dir, "Create#{first_release}.hx"),
          File.join(controllers_dir, *@namespace, "#{first_release}Controller.hx"),
        ]
        @plural = earlier.any? { |path| File.file?(File.join(root, path)) } ? first_release : self.class.pluralize_class(@model)
        @table = self.class.table_of(File.join(root, models_dir, *@namespace, "#{@model}.hx")) || [*@namespace, collection].join("_")
      end

      # `order_item`, the name of one record.
      def resource
        Common.file_name(model)
      end

      # `admin_order_item`, the key that Rails gives the form of the model.
      def resource_key
        [*namespace, resource].join("_")
      end

      # `order_items`, the name of many records and of the route.
      def collection
        Common.file_name(plural)
      end

      # The route helper of the collection, without `_path`. Rails adds `_index`
      # when the plural is also the singular: `news_index_path`.
      def collection_route
        name = [*namespace, collection].join("_")
        Inflections.singularize(collection) == collection ? "#{name}_index" : name
      end

      def migration
        "Create#{namespace.map { |part| Common.camelize(part) }.join}#{plural}"
      end

      def controller
        "#{plural}Controller"
      end

      # `Admin::Category`, the name in Ruby.
      def ruby_class
        [*namespace.map { |part| Common.camelize(part) }, model].join("::")
      end

      # `models.admin` for the root package `models`.
      def package(root_package)
        [root_package, *namespace].join(".")
      end

      # `models.admin.Category`, the type path of the model.
      def haxe_path
        "#{package("models")}.#{model}"
      end

      # `src_haxe/models/admin` for the directory `src_haxe/models`.
      def directory(root_directory)
        File.join(root_directory, *namespace)
      end

      private

      def validate!
        raise Error, "Model name must be a safe Haxe class name" unless model.match?(/\A[A-Z][A-Za-z0-9_]*\z/)

        self.class.check_namespace!(namespace, model)
      end
    end
  end
end

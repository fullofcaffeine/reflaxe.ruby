# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "../../lib/hxruby/generators/model_names"
require_relative "../../lib/hxruby/generators/scaffold"

# The names that the generators derive from a model name. They are the ones of
# `rails generate`, and an app from an earlier release keeps its own.
class HXRubyModelNamesTest < Minitest::Test
  Names = HXRuby::Generators::ModelNames

  def setup
    @root = Dir.mktmpdir("hxruby-model-names.")
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def test_names_are_the_ones_of_rails
    {
      "Category" => %w[categories CategoriesController CreateCategories categories],
      "Person" => %w[people PeopleController CreatePeople people],
      "Status" => %w[statuses StatusesController CreateStatuses statuses],
      "Box" => %w[boxes BoxesController CreateBoxes boxes],
      "Child" => %w[children ChildrenController CreateChildren children],
      "News" => %w[news NewsController CreateNews news_index],
      "Todo" => %w[todos TodosController CreateTodos todos],
      "OrderItem" => %w[order_items OrderItemsController CreateOrderItems order_items],
      "SalesPerson" => %w[sales_people SalesPeopleController CreateSalesPeople sales_people],
      "HTMLPage" => %w[html_pages HTMLPagesController CreateHTMLPages html_pages],
      "Admin::Category" => %w[admin_categories CategoriesController CreateAdminCategories admin_categories],
    }.each do |model, expected|
      names = Names.new(model, root: @root)
      assert_equal expected, [names.table, names.controller, names.migration, names.collection_route], model
    end
  end

  def test_a_namespace_is_a_package
    names = Names.new("back_office/order_item", root: @root)

    assert_equal ["BackOffice::OrderItem", "models.back_office", "src_haxe/models/back_office"],
      [names.ruby_class, names.package("models"), names.directory("src_haxe/models")]
    assert_raises(HXRuby::Generators::Error) { Names.new("Class::Todo", root: @root) }
    assert_raises(HXRuby::Generators::Error) { Names.new("../Todo", root: @root) }
  end

  def test_a_plural_model_name_has_a_singular
    assert_equal "Category", Names.singular_of_plural("Categories", root: @root, models_dir: "src_haxe/models")
    assert_equal "Admin::Person", Names.singular_of_plural("admin/people", root: @root, models_dir: "src_haxe/models")
    assert_nil Names.singular_of_plural("Category", root: @root, models_dir: "src_haxe/models")
    assert_nil Names.singular_of_plural("News", root: @root, models_dir: "src_haxe/models")
    assert_nil Names.singular_of_plural("Status", root: @root, models_dir: "src_haxe/models")
    source("models/Settings.hx", "package models;")
    assert_nil Names.singular_of_plural("Settings", root: @root, models_dir: "src_haxe/models")
  end

  def test_an_earlier_app_keeps_its_table_and_its_files
    source("models/Category.hx", "@:railsModel(\"categorys\")\nclass Category extends rails.active_record.Base<Category> {}\n")
    source("migrations/CreateCategorys.hx", "")

    names = Names.new("Category", root: @root)
    assert_equal %w[categorys CategorysController CreateCategorys], [names.table, names.controller, names.migration]
  end

  # A table that is not named after the model, and no file of an earlier scaffold.
  def test_the_table_of_an_existing_model_wins
    source("models/Category.hx", "@:railsModel('legacy_cats')\nclass Category {}\n")

    names = Names.new("Category", root: @root)
    assert_equal %w[legacy_cats CategoriesController], [names.table, names.controller]
  end

  # `bin/rails generate` runs with Active Support, and the app can add rules. A
  # Rake task did not run the initializers, so the generator loads the rules.
  def test_the_rules_of_the_app_count
    FileUtils.mkdir_p(File.join(@root, "config", "initializers"))
    File.write(File.join(@root, "config", "initializers", "inflections.rb"), "ActiveSupport::Inflector.rules['cafe'] = 'cafeterias'\n")
    script = <<~RUBY
      module ActiveSupport
        module Inflector
          def self.rules = (@rules ||= {})
          def self.pluralize(word) = rules.fetch(word, word + "s")
          def self.singularize(word) = rules.key(word) || word.delete_suffix("s")
        end
      end
      App = Struct.new(:root) { def initialized? = false }
      module Rails
        def self.application = @application ||= App.new(ARGV.fetch(0))
      end
      require "hxruby/generators/model_names"
      puts HXRuby::Generators::ModelNames.new("Cafe", root: ARGV.fetch(0)).table
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-I", File.expand_path("../../lib", __dir__), "-e", script, @root)

    assert status.success?, output
    assert_equal "cafeterias\n", output
  end

  private

  def source(path, text)
    file = File.join(@root, "src_haxe", path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, text)
  end
end

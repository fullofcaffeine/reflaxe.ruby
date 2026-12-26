# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "minitest/autorun"
require "tmpdir"
require_relative "../../lib/hxruby/generators/adopt"

# Reads Ruby source for `hxruby:adopt`. Each expectation is also a fact of Ruby:
# `test_ruby_agrees` runs the same source and asks Ruby for its public methods.
class HXRubyRubySourceTest < Minitest::Test
  VISIBILITY = <<~RUBY
    module Shop
      class Tax
        def initialize(rate, country = "NL"); end
        def rate(x) = x
        def later; end
        private :later
        def listed; end
        def quoted; end
        private("quoted")
        private %i[listed]
        private def inline; end
        class << self
          def build(a) = new(a)
          private
          def hidden_build; end
        end
        def self.secret; end
        private_class_method :secret
        private_class_method def self.inline_secret; end
        private
        def helper; end
        def self.still_public; end
        public
        def open_again; end
        protected
        def compared; end
      end
      module Slug
        module_function
        def make(text) = text
      end
      module Format
        extend self
        def money(cents) = cents
      end
      module Named
        def pick; end
        def other; end
        module_function :pick
      end
    end
  RUBY

  def constants(source) = HXRuby::Generators::RubySource.constants(source)

  def names(nodes) = nodes.map { |node| HXRuby::Generators::RubySource.method_name(node) }

  def test_only_public_methods_are_read
    tax = constants(VISIBILITY).find { |constant| constant.name == "Shop::Tax" }
    assert_equal %w[rate open_again], names(tax.methods)
    assert_equal %w[build still_public], names(tax.singleton_methods)
    assert_equal "initialize", names([tax.constructor]).first
  end

  def test_ruby_agrees
    scope = Module.new
    scope.module_eval(VISIBILITY)
    shop = scope.const_get(:Shop)
    constants(VISIBILITY).drop(1).each do |constant|
      ruby = shop.const_get(constant.name.delete_prefix("Shop::"))
      own = ruby.singleton_class.public_instance_methods(false).map(&:to_s)
      own |= ruby.public_instance_methods(false).map(&:to_s) if constant.module? && ruby.singleton_class.include?(ruby)
      assert_equal own.sort, names(constant.singleton_methods).sort, constant.name
      assert_equal ruby.public_instance_methods(false).map(&:to_s).sort, names(constant.methods).sort, constant.name
    end
  end

  def test_nested_names
    source = "module A\n module B\n  module C\n  end\n  class ::Top\n  end\n end\nend\nclass Host::Inner\n module Ext\n end\nend\n"
    assert_equal %w[A A::B A::B::C Top Host::Inner Host::Inner::Ext], constants(source).map(&:name)
  end

  def test_arguments
    source = "class A\n def a(x, y = 1); end\n def b((x, y), z); end\n def c(*x); end\n def d(k:); end\n def e(&b); end\n def f(...); end\n def g = 1\nend\n"
    params = constants(source).first.methods.map { |node| HXRuby::Generators::RubySource.params(node) }
    assert_equal [["x", false], ["y", true]], params[0][:args].map { |arg| arg.values_at(:name, :optional) }
    assert_equal [false, true, true, true, true, true, false], params.map { |entry| entry[:complex] }
  end

  def test_source_that_is_not_ruby
    assert_nil constants("class A\n def")
  end

  def test_extension_with_nested_class_methods
    contracts = extension(<<~RUBY)
      module A
        module B
          module Taggable
            extend ActiveSupport::Concern
            def tags; end
            module ClassMethods
              def tagged(name); end
              private
              def hidden; end
            end
            class_methods do
              def untagged; end
            end
          end
        end
      end
    RUBY
    assert_equal ["A::B::Taggable"], contracts.map { |contract| contract[:module_name] }
    assert_equal %w[tags], contracts.first[:instance].map { |method| method[:ruby_name] }
    assert_equal %w[tagged untagged], contracts.first[:class_methods].map { |method| method[:ruby_name] }.sort
  end

  # Haxe refuses a class with two fields of one name, and has no operator methods.
  def test_the_contract_has_each_haxe_name_once
    haxe = service("Account", <<~RUBY)
      class Account
        def name; end
        def name=(value); end
        def ==(other); end
        def default; end
        def call; end
        def self.call; end
      end
    RUBY
    assert_equal %w[name defaultValue call], haxe.scan(/public (?:static )?function (\w+)/).flatten
    assert_includes haxe, "@:native(\"default\")"
    assert_includes haxe, "// Review required: skipped name=: the Haxe name name is already used for the Ruby method name."
    assert_includes haxe, "// Review required: skipped call: an instance method already has the Haxe name call."
    assert_includes haxe, "// Review required: skipped ==: Haxe has no method with this name."
  end

  private

  def extension(source)
    with_source(source) { |path, _root| HXRuby::Generators::Adopt.const_get(:ExtensionSourceParser).new(path).contracts }
  end

  def service(name, source)
    with_source(source) do |path, root|
      capture_io { HXRuby::Generators::Adopt.run(["--output", root, "--service", name, "--service-source", File.basename(path)]) }
      File.read(Dir.glob(File.join(root, "**", "#{name}.hx")).first)
    end
  end

  def with_source(source)
    Dir.mktmpdir("hxruby-ruby-source.") do |root|
      root = File.realpath(root)
      path = File.join(root, "source.rb")
      File.write(path, source)
      yield path, root
    end
  end
end

# frozen_string_literal: true

require "ripper"

module HXRuby
  module Generators
    # Reads the public methods of the classes and modules in Ruby source, for
    # `hxruby:adopt`. The source is parsed and never executed.
    #
    # Haxe checks a call against the contract that is made from this result. So a
    # method that Ruby refuses to a caller must not be in it: private and
    # protected methods are left out, also when `private :name` follows the
    # method. What Ruby decides at run time (`define_method`, `included do`,
    # methods in an `if`) is not seen.
    module RubySource
      # `methods` and `singleton_methods` are Ripper `:def` and `:defs` nodes.
      Constant = Struct.new(:name, :module?, :constructor, :methods, :singleton_methods, keyword_init: true)

      # Ruby makes these private in each class.
      ALWAYS_PRIVATE = %w[initialize initialize_copy initialize_clone initialize_dup respond_to_missing?].freeze
      VISIBILITIES = %w[public private protected].freeze

      module_function

      # Each class and module of the source, an outer one before the ones in it,
      # or nil if the source is not valid Ruby.
      def constants(source)
        tree = Ripper.sexp(source)
        tree && collect(tree, nil)
      end

      # The name of a `:def` or `:defs` node, and the line of that name.
      def method_name(node) = name_token(node)[1]
      def method_line(node) = name_token(node)[2][0]

      # `args` are the required and optional arguments, with the default value of
      # an optional one. `complex` says that the method also has other ones.
      def params(node)
        params = node[0] == :def ? node[2] : node[4]
        params = params[1] if params&.first == :paren
        return { args: [], complex: false } unless params&.first == :params

        required, optional, *others = params.drop(1)
        required ||= []
        # `def pair((a, b))` takes one argument that has no name.
        named = required.select { |arg| arg[0] == :@ident }
        args = named.map { |arg| { name: arg[1], optional: false, default: nil } }
        args += (optional || []).map { |arg, default| { name: arg[1], optional: true, default: default } }
        { args: args, complex: others.any? || named.length < required.length }
      end

      def name_token(node) = node[0] == :def ? node[1] : node[3]

      def collect(node, namespace)
        return [] unless node.is_a?(Array)
        return node.flat_map { |child| collect(child, namespace) } unless %i[class module].include?(node[0])

        name = constant_name(node[1], namespace)
        body = Body.new(node.last)
        constant = Constant.new(
          name: name, module?: node[0] == :module, constructor: body.constructor,
          methods: body.methods, singleton_methods: body.singleton_methods
        )
        [constant, *body.other_statements.flat_map { |statement| collect(statement, name) }]
      end

      def constant_name(node, namespace)
        case node[0]
        when :top_const_ref then node[1][1]
        when :const_path_ref then "#{constant_name(node[1], namespace)}::#{node[2][1]}"
        else [namespace, node[1][1]].compact.join("::")
        end
      end

      # Sorts the statements of one class, module, or `class << self` body.
      class Body
        attr_reader :other_statements

        def initialize(body)
          @methods = []
          @singleton_methods = []
          @other_statements = []
          @visibility = "public"
          @extends_self = false
          statements = body&.first == :bodystmt ? body[1] : []
          statements.each { |statement| read(statement) }
        end

        def constructor = @methods.reverse.find { |entry| entry[:name] == "initialize" }&.fetch(:node)
        def methods = visible(@methods).reject { |node| ALWAYS_PRIVATE.include?(RubySource.method_name(node)) }

        # `extend self` is above the methods that it makes callable on the module.
        def singleton_methods = visible(@singleton_methods) | (@extends_self ? methods : [])

        private

        def visible(entries) = entries.select { |entry| entry[:visibility] == "public" }.map { |entry| entry[:node] }

        def read(statement)
          case statement[0]
          when :def then define(statement, @visibility)
          when :defs then define_singleton(statement)
          when :sclass
            add_singleton(Body.new(statement[2]).methods) if own?(statement[1])
          when :vcall, :command, :method_add_arg then call(statement)
          when :method_add_block
            # `class_methods do` of ActiveSupport::Concern.
            add_singleton(Body.new(statement[2][2]).methods) if called_name(statement[1]) == "class_methods"
          else @other_statements << statement
          end
        end

        def define(node, visibility)
          entry = { name: RubySource.method_name(node), node: node, visibility: visibility }
          if visibility == "module_function"
            # The module keeps a private copy of the method.
            @singleton_methods << entry.merge(visibility: "public")
            entry[:visibility] = "private"
          end
          @methods << entry
        end

        def define_singleton(node)
          return unless own?(node[1])

          @singleton_methods << { name: RubySource.method_name(node), node: node, visibility: "public" }
        end

        def add_singleton(nodes)
          @singleton_methods.concat(nodes.map { |node| { name: RubySource.method_name(node), node: node, visibility: "public" } })
        end

        def own?(target) = target == [:var_ref, [:@kw, "self", target.dig(1, 2)]]

        # `private`, `private :name`, `private def name`, and the calls like it.
        def call(statement)
          name = called_name(statement)
          arguments = arguments(statement)
          case name
          when *VISIBILITIES, "module_function"
            return @visibility = name if arguments.empty?

            arguments.each { |argument| change(argument, name) }
          when "private_class_method", "public_class_method"
            arguments.each do |argument|
              read(argument) if argument[0] == :defs
              each_name(argument) { |method| set(@singleton_methods, method, name.delete_suffix("_class_method")) }
            end
          when "extend"
            @extends_self = true if arguments.any? { |argument| own?(argument) }
          end
        end

        def change(argument, visibility)
          return define(argument, visibility) if argument[0] == :def

          each_name(argument) do |method|
            if visibility == "module_function"
              add_singleton(@methods.select { |entry| entry[:name] == method }.map { |entry| entry[:node] })
              set(@methods, method, "private")
            else
              set(@methods, method, visibility)
            end
          end
        end

        def set(entries, method, visibility)
          entries.each { |entry| entry[:visibility] = visibility if entry[:name] == method }
        end

        def each_name(argument, &block)
          case argument[0]
          when :symbol_literal then yield argument.dig(1, 1, 1)
          when :string_literal, :def, :defs
            yield argument[0] == :string_literal ? argument.dig(1, 1, 1) : RubySource.method_name(argument)
          when :@tstring_content then yield argument[1]
          when :array then (argument[1] || []).each { |item| each_name(item, &block) }
          end
        end

        def called_name(node)
          node = node[1] if node[0] == :method_add_arg
          %i[vcall command fcall].include?(node[0]) ? node[1][1] : nil
        end

        def arguments(node)
          list = node[2]
          list = list[1] if list&.first == :arg_paren
          list&.first == :args_add_block ? list[1] : []
        end
      end
      private_constant :Body
    end
  end
end

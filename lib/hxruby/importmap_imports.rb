# frozen_string_literal: true

require "pathname"
require "strscan"
require_relative "generators/common"

module HXRuby
  # Changes the relative module imports of compiled client code to importmap
  # names: `./shared/Hooks.js` becomes `railshx/shared/Hooks`.
  #
  # The browser asks for a relative import by its plain path. Rails serves an
  # asset under a digested path and maps the importmap name to it, so only the
  # name finds the file (and its preload) in production.
  #
  # This is the only implementation. The `hxruby:*` tasks and the todoapp build
  # (scripts/rails/todoapp.js) both call it, so the browser tests of the todoapp
  # cover the code that apps ship with.
  #
  # The source is read as JavaScript tokens, not with one pattern, so text that
  # looks like an import in a comment, a string, a template or a regular
  # expression stays as written. Only the text between the quotes of a specifier
  # changes. Line ends and line numbers stay the same, and so do the lines of a
  # source map.
  module ImportmapImports
    module_function

    # Rewrites every `.js` file below `module_root`, in place.
    def rewrite_tree(module_root, import_root, app_root: Dir.pwd)
      root = File.expand_path(module_root)
      return unless Dir.exist?(root)

      common = HXRuby::Generators::Common
      common.assert_canonical_inside_root!(root, app_root, reject_leaf_symlink: true)
      Dir.glob(File.join(root, "**", "*.js")).each do |path|
        common.assert_canonical_inside_root!(path, app_root, reject_leaf_symlink: true)
        original = File.binread(path)
        rewritten = rewrite(original) { |specifier| importmap_name(specifier, path, root, import_root) }
        common.write_without_following_symlinks(path, rewritten) if rewritten != original
      end
    end

    # Returns `source` with each relative `.js` specifier replaced by the value
    # of the block. A nil value keeps the specifier.
    def rewrite(source)
      bytes = source.b
      output = +"".b
      copied = 0
      Specifiers.new(bytes).each do |start, length|
        name = yield bytes.byteslice(start, length).force_encoding(Encoding::UTF_8)
        next unless name

        output << bytes.byteslice(copied, start - copied) << name.b
        copied = start + length
      end
      output << bytes.byteslice(copied, bytes.bytesize - copied)
      output.force_encoding(source.encoding)
    end

    # A file outside the module root has no importmap name below `import_root`.
    def importmap_name(specifier, path, root, import_root)
      target = File.expand_path(specifier, File.dirname(path))
      return unless target.start_with?("#{root}#{File::SEPARATOR}")

      "#{import_root}/#{Pathname.new(target).relative_path_from(Pathname.new(root)).to_s.delete_suffix(".js")}"
    end

    # Finds the relative `.js` specifiers of `import`, `export ... from` and
    # `import()` in JavaScript source.
    class Specifiers
      RELATIVE = %r{\A\.\.?/[^\\]*\.js\z}n
      CANDIDATE = %r{["'`]\.\.?/[^"'`\\\r\n]*\.js["'`]}n
      BLANK = %r{(?:\s+|//[^\r\n]*|/\*.*?\*/)+}mn
      CALL_CONTINUES = /#{BLANK.source.delete_suffix("+")}*[,)]/mn
      WORD = /[A-Za-z_$#\x80-\xff][\w$\x80-\xff]*/n
      NUMBER = /\d[\w.]*/n
      STRING = /"(?:[^"\\\r\n]|\\(?:\r\n|.))*"|'(?:[^'\\\r\n]|\\(?:\r\n|.))*'/mn
      REGEX = %r{/(?:[^/\\\[\r\n]|\\.|\[(?:[^\]\\\r\n]|\\.)*\])+/[a-z]*}n
      TEMPLATE_TEXT = /(?:[^`\\$]|\\.|\$(?!\{))*/mn
      # A `/` after one of these words starts a regular expression.
      VALUE_FOLLOWS = %w[return typeof instanceof in of new delete void throw case do else yield await].freeze
      CONDITION_FOLLOWS = %w[if while for with].freeze

      def initialize(source)
        @source = source
        @scanner = StringScanner.new(source)
        # The kind of each open bracket, and of the bracket that closed last.
        @open = []
        @previous = nil
        @before = nil
        @value_ended = false
      end

      # Yields the byte offset and the byte length of each specifier, in order.
      def each
        # Compiled modules have their imports at the top, so the scan ends at the
        # last text that can be a specifier.
        last = @source.rindex(CANDIDATE)
        return unless last

        until @scanner.eos? || @scanner.pos > last
          next if @scanner.skip(BLANK)

          start = @scanner.pos
          read_token
          yield start + 1, @text.bytesize if @text && specifier?(@text)
          remember(start)
        end
      end

      private

      # Reads one token. `@text` is the text of a complete string or template.
      def read_token
        @text = nil
        @kind = :mark
        @ended = false
        if @scanner.skip(WORD)
          @kind = :word
          word = @scanner.matched
          @ended = @previous == "." || !(VALUE_FOLLOWS.include?(word) || CONDITION_FOLLOWS.include?(word))
        elsif @scanner.skip(NUMBER)
          value
        elsif (text = @scanner.scan(STRING))
          value(text.byteslice(1, text.bytesize - 2))
        else
          mark(@scanner.get_byte)
        end
      end

      def value(text = nil)
        @text = text
        @kind = :value
        @ended = true
      end

      def mark(byte)
        case byte
        when "`" then template(@scanner.pos)
        when "/" then regex
        when "." then @scanner.skip(/\.\./n)
        when "+", "-" then @ended = @value_ended if @scanner.skip(/#{Regexp.escape(byte)}/n)
        when "(" then @open << (CONDITION_FOLLOWS.include?(@previous) && @before != "." ? :condition : :group)
        when "[" then @open << :group
        when "{" then @open << (block? ? :block : :group)
        when ")", "]" then @ended = @open.pop != :condition
        when "}" then close_brace
        end
      end

      # The `{` of a statement block (after `=>` too), and not of an object or a class value.
      def block?
        @previous.nil? || [";", "{", "}", ")", "else", "do", "try", "finally", ">"].include?(@previous) || @value_ended
      end

      def close_brace
        case @open.pop
        when :template then template(nil)
        when :group then @ended = true
        end
      end

      # Reads template text up to its end or up to `${`. Only a template without
      # a `${` has a known text. A backtick that never closes is not a template.
      def template(start)
        resume = @scanner.pos
        @scanner.skip(TEMPLATE_TEXT)
        if @scanner.skip(/`/n)
          value(start && @source.byteslice(start, @scanner.pos - 1 - start))
        elsif @scanner.skip(/\$\{/n)
          @open << :template
        else
          @scanner.pos = resume
        end
      end

      def regex
        return if @value_ended

        @scanner.pos -= 1
        if @scanner.skip(REGEX)
          value
        else
          @scanner.pos += 1
        end
      end

      # `import("./a.js" + version)` has no complete specifier.
      def specifier?(text)
        RELATIVE.match?(text) && import_position? && (!@call || @scanner.check(CALL_CONTINUES))
      end

      # `from "x"` is only valid in an import or an export. `a.import("x")` calls
      # an ordinary method.
      def import_position?
        @call = @previous == "(" && @before == "import" && @before_call != "."
        @call || (%w[import from].include?(@previous) && @before != ".")
      end

      def remember(start)
        @before_call = @before
        @before = @previous
        @previous = @kind == :value ? :value : @source.byteslice(start, @scanner.pos - start)
        @value_ended = @ended
      end
    end
    private_constant :Specifiers
  end
end

# frozen_string_literal: true

require_relative "diagnostic_codes"
require_relative "generators/translations"

module HXRuby
  # Rails-level hints for plain Haxe type errors.
  #
  # Some RailsHx checks are ordinary Haxe typing: a missing route helper is a
  # missing static field of the generated route extern, and a missing partial
  # local is a missing field of an anonymous object. The Haxe typer writes those
  # messages, so they name no Rails concept and give no next step.
  #
  # After a failed `haxe` run, the Rake tasks and the compiles of a watcher
  # (HXRuby::CompileServer) pass the compiler's error output to this module. It
  # recognises a closed list of message shapes and returns one hint for each.
  # The callers print each hint as a `[hxruby] hint:` line after the compiler
  # output. A hint never replaces or changes a compiler message, and output that
  # matches no shape gets no hint.
  #
  # The shapes are matched as text because Haxe 4.3 has no hook that lets a
  # macro add to a typer error. Each shape has a stable code in
  # HXRuby::DiagnosticCodes (`RHX3001`, ...). The printed hint lines do not
  # show it; `FORMAT=json` output does (HXRuby::Diagnostics).
  module DiagnosticHints
    PREFIX = "hint: "
    # A failed build can repeat one mistake many times. More hints than this
    # would hide the compiler output that they follow.
    LIMIT = 8
    ROUTES_COMMAND = "bundle exec rake hxruby:gen:routes"

    ANSI = /\e\[[0-9;]*[A-Za-z]/
    # Both report formats print `path/File.hx:12: characters 3-9` (or `lines`).
    LOCATION = /((?:[A-Za-z]:)?[^\s:]+\.hx):(\d+): (?:character|line)s? /
    ROUTE_MISSING = /Class<(?:[\w.]+\.)?Routes> has no field (\w+)/
    ROUTE_PARAM_MISSING = /Not enough arguments, expected (\w+):rails\.routing\.RouteParam/
    TOO_MANY_ARGUMENTS = /Too many arguments/
    ROUTE_CALL = /\bRoutes\.\w+\(/
    MISSING_FIELDS = /Object requires fields?:? ?([\w, ]+)/
    EXTRA_FIELD = /has extra field (\w+)/
    ARGUMENT = /For function argument '(\w+)'/
    FIELD_REF_MISSING = /rails\.active_record\.Field<([\w.]+),.*\} has no field (\w+)/
    MODEL_FIELD_MISSING = /(?:\A|[\s:])(models\.[A-Z]\w*) has no field (\w+)/
    LOCALS_FIELD_MISSING = /(?:\A|[\s:])([\w.]*Locals) has no field (\w+)/
    MARKUP_UNTERMINATED = /Unterminated markup literal/
    ACTIVE_RECORD = /rails\.active_record\./
    # The arguments of `where`, `create` and `update` that name columns. A
    # generated model method such as `Todo.where` names its argument `attrs`;
    # the methods of a relation such as `user.todos.where` name it `criteria`.
    COLUMN_ARGUMENTS = %w[attrs criteria].freeze
    # The overload of a generated model method. The first group is the object
    # type that lists the columns, which are all optional.
    COLUMN_OVERLOAD = /Overload resolution failed for \(attrs : (\{ \?.*?\})\) ->/
    # A value of the wrong type. An object on one of the sides is not a value
    # of a column: Haxe prints that for the overload that takes a predicate.
    VALUE_TYPE = /: ([\w.<>]+) should be (?!rails\.)([\w.<>]+)\z/

    # The classes that `hxruby:translations` writes: `Class<i18n.Texts>` for the
    # root, and `i18n._Texts.Texts_todos_index` for a level.
    TEXT_MISSING = /(?:Class<(?:[\w.]+\.)?(?<root>\w+)>|(?:\A|[\s:.])_(?<module>\w+)\.\k<module>(?<level>_\w+)) has no field (?<name>\w+)/
    TEXT_VALUES = /Not enough arguments, expected values:/

    # One hint: the index of the output line that it explains, the stable
    # code of its shape, the source location when one is known, and the text.
    Entry = Struct.new(:index, :code, :file, :line, :text, keyword_init: true)

    module_function

    # Every hint for the error output of one failed `haxe` run, in the order
    # of the errors, with no limit. `HXRuby::Diagnostics` attaches each one to
    # the compiler error that covers its output line.
    def entries(output, root: Dir.pwd)
      lines = output.to_s.gsub(ANSI, "").lines.map(&:chomp)
      lines.each_with_index.filter_map do |line, index|
        code, text = coded_hint_for(line, index, lines, root)
        next if text.nil?

        file, number = location_before(lines, index)
        Entry.new(index: index, code: code, file: file, line: number&.to_i, text: text)
      end
    end

    # The hints for the error output of one failed `haxe` run, in the order of
    # the errors. `root` is the directory that the compiler ran in; a relative
    # source path in a message is read from there.
    def hints(output, root: Dir.pwd)
      found = entries(output, root: root).map do |entry|
        entry.file ? "#{entry.file}:#{entry.line}: #{entry.text}" : entry.text
      end
      found.uniq.first(LIMIT)
    end

    # The lines that the Rake tasks print.
    def messages(output, root: Dir.pwd)
      hints(output, root: root).map { |hint| "#{PREFIX}#{hint}" }
    end

    def hint_for(line, index, lines, root)
      coded_hint_for(line, index, lines, root)&.last
    end

    # The code name and the hint text for one output line, or nil.
    def coded_hint_for(line, index, lines, root)
      name, text = named_hint_for(line, index, lines, root)
      text.nil? ? nil : [HXRuby::DiagnosticCodes.code(name), text]
    end

    def named_hint_for(line, index, lines, root)
      if (match = TEXT_MISSING.match(line)) && (file = text_file(match[:root] || match[:module], root))
        missing_text_hint(match, file)
      elsif TEXT_VALUES.match?(line) && text_call?(lines, index, root)
        ["text-value-missing", "The text has values, and the call gives none. Add an object with the names that the message lists, for example `({count: 3})`."]
      elsif TOO_MANY_ARGUMENTS.match?(line) && text_call?(lines, index, root)
        ["text-value-unknown", "The text of the default locale has no `%{...}`, so its call takes no value."]
      elsif (match = MISSING_FIELDS.match(line)) && argument(lines, index) == "values" && text_call?(lines, index, root)
        names = match[1].split(",").map { |name| "`#{name.strip}`" }.join(", ")
        ["text-value-missing", "The text has a value for #{names}, and the call does not give it."]
      elsif (match = EXTRA_FIELD.match(line)) && argument(lines, index) == "values" && text_call?(lines, index, root)
        ["text-value-unknown", "The text of the default locale has no value `#{match[1]}`. The message lists the values that it has. " \
          "Remove this one, or add it to the text in the locale file."]
      elsif (match = ROUTE_MISSING.match(line))
        ["route-helper-missing", "`#{match[1]}` is not a route helper. For a new route, add the route and run `#{ROUTES_COMMAND}` " \
          "to refresh the route externs. For a wrong name, use a helper that the route extern declares."]
      elsif (match = ROUTE_PARAM_MISSING.match(line))
        ["route-param-missing",
         "The route helper needs a value for its `#{match[1]}` path param, for example `Routes.todoPath(todo.id)`."]
      elsif TOO_MANY_ARGUMENTS.match?(line) && route_call?(lines, index, root)
        ["route-helper-extra-argument", "The route helper takes one value for each `:param` of its path, and no other argument. " \
          "See its signature in the route extern. If the route changed, run `#{ROUTES_COMMAND}`."]
      elsif (match = MISSING_FIELDS.match(line)) && argument(lines, index) == "locals"
        missing = match[1].split(",").map(&:strip).reject(&:empty?).map { |name| "`#{name}`" }
        subject = missing.length > 1 ? "locals #{missing.join(', ')}. Add them" : "local #{missing.first}. Add it"
        ["render-local-missing", "The render does not pass the template #{subject} to the locals object. " \
          "The locals type of the view class declares the required names."]
      elsif (match = EXTRA_FIELD.match(line))
        extra_field_hint(match[1], lines, index)
      elsif (match = VALUE_TYPE.match(line)) && column_argument?(lines, index)
        column_value_hint(match[1], match[2], lines, index, root)
      elsif (match = FIELD_REF_MISSING.match(line) || MODEL_FIELD_MISSING.match(line))
        ["model-column-unknown", "`#{match[2]}` is not a column of #{match[1]}. Use a field that the model declares. " \
          "For a new column, add a `@:railsColumn` field to the model and a migration."]
      elsif (match = LOCALS_FIELD_MISSING.match(line))
        ["template-local-undeclared", "The template reads `#{match[2]}`, which its locals type #{match[1]} does not declare. " \
          "Correct the name, or add the field to #{match[1]} and pass it at each render."]
      elsif MARKUP_UNTERMINATED.match?(line)
        # The Haxe lexer ends the markup, before a macro runs. After a `<` in an
        # attribute, such as `Template<Locals>`, it does not see the last `/>`.
        ["markup-literal-unterminated", "Haxe did not find the end of the markup. If the outer tag ends with `/>` and an attribute contains `<`, " \
          "as in `Template<Locals>`, write a closing tag (`<partial ...></partial>`) or put the tag in a fragment (`<>...</>`). " \
          "`Template.of(View)` needs no `: Template<Locals>`. If not, close the outer tag."]
      end
    end

    def missing_text_hint(match, file)
      source = File.read(file, encoding: Encoding::UTF_8)
      name = match[:name]
      type = "#{match[:root] || match[:module]}#{match[:level]}"
      level = source[/^(?:private )?extern class #{Regexp.escape(type)}(?: extends TextGroup)? \{\n(.*?)^\}/m, 1].to_s
      close = DidYouMean::SpellChecker.new(dictionary: level.scan(/(?:function|var) (\w+)\(/).flatten).correct(name).first if defined?(DidYouMean::SpellChecker)
      # The right name at another level: a forgotten or a wrong part of the path.
      keys = source.scan(/@:railsText\("([^"]+)"\) public (?:static )?function #{Regexp.escape(name)}\(/).flatten
      hint = if close
               " Did you mean `#{close}`?"
             elsif keys.any?
               " The locale file has it as #{keys.first(3).join(", ")}."
             end
      ["text-key-missing", "`#{name}` is not a key at this level of the locale file of the default locale.#{hint} " \
        "For a new text, add it to the locale file: the next `bundle exec rake hxruby:compile`, or the running watcher, updates #{File.basename(file)}."]
    end

    # The generated file with the texts of the class `name`, or nil.
    def text_file(name, root)
      text_files(root).find { |path| File.basename(path, ".hx") == name }
    end

    def text_files(root)
      HXRuby::Generators::Translations.outputs(File.expand_path(root))
    rescue HXRuby::Generators::Error
      []
    end

    # True when the source line calls a text.
    def text_call?(lines, index, root)
      names = text_files(root).map { |path| File.basename(path, ".hx") }
      names.any? && source_line(lines, index, root)&.match?(/\b(?:#{names.join("|")})\.\w/)
    end

    def extra_field_hint(name, lines, index)
      case argument(lines, index)
      when "locals"
        ["render-local-undeclared", "The render passes `#{name}`, which the template's locals type does not declare. " \
          "Remove it, or add the field to the locals type of the view class."]
      when *COLUMN_ARGUMENTS
        return nil unless column_argument?(lines, index)

        close = closest_column(name, lines, index)
        ["model-attribute-unknown", "`#{name}` is not a model column. #{"Did you mean `#{close}`? " if close}" \
          "Use the camelCase name of a field that the model declares."]
      end
    end

    def column_value_hint(actual, expected, lines, index, root)
      column = attribute_before(lines, index, root)
      expected = expected[/\ANull<(.+)>\z/, 1] || expected
      ["model-attribute-type", "The value#{" of `#{column}`" if column} does not have the type of its model column. " \
        "The column takes `#{expected}`, and the value is `#{actual}`. Pass or convert to a `#{expected}`."]
    end

    # True for a message about an argument that holds model columns.
    def column_argument?(lines, index)
      COLUMN_ARGUMENTS.include?(argument(lines, index)) &&
        same_position_block(lines, index).any? { |other| ACTIVE_RECORD.match?(other) || COLUMN_OVERLOAD.match?(other) }
    end

    # The declared column with a name close to `name`, or nil. Haxe prints the
    # columns in the overload that failed. The columns of the model itself come
    # before those of an association, which are in an inner object.
    def closest_column(name, lines, index)
      return nil unless defined?(DidYouMean::SpellChecker)

      type = same_position_block(lines, index).filter_map { |line| line[COLUMN_OVERLOAD, 1] }.last
      return nil if type.nil?

      own = type[1..-2]
      nil while own.gsub!(/\{[^{}]*\}/, "")
      [own, type].each do |part|
        close = DidYouMean::SpellChecker.new(dictionary: part.scan(/\?(\w+) :/).flatten).correct(name).first
        return close if close
      end
      nil
    end

    # The attribute name before the value at the reported position:
    # `completed` for the value in `{completed: "no"}`.
    def attribute_before(lines, index, root)
      location = lines[index][/#{LOCATION}(\d+)/o] && Regexp.last_match
      return nil if location.nil?

      source = File.foreach(File.expand_path(location[1], root)).lazy.drop(location[2].to_i - 1).first
      source&.scrub&.slice(0, location[3].to_i - 1)&.[](/(\w+)\s*:\s*\z/, 1)
    rescue SystemCallError, ArgumentError
      nil
    end

    # Haxe prints `... For function argument 'name'` on the line after the
    # message that it explains.
    def argument(lines, index)
      following = lines[index + 1, 2] || []
      following.each do |line|
        match = ARGUMENT.match(line)
        return match[1] if match
      end
      nil
    end

    # `Too many arguments` names no type. The call is a route helper when the
    # source line calls the route extern.
    def route_call?(lines, index, root)
      source_line(lines, index, root)&.match?(ROUTE_CALL)
    end

    # The source line that the message at `index` names, or nil.
    def source_line(lines, index, root)
      location = location_before(lines, index)
      return nil if location.nil?

      path = File.expand_path(location[0], root)
      File.file?(path) ? File.foreach(path).lazy.drop(location[1].to_i - 1).first&.scrub : nil
    rescue SystemCallError, ArgumentError
      nil
    end

    # The file and line of the message at `index`. The default format has them
    # on the same line; the pretty format has them on an earlier line.
    def location_before(lines, index)
      index.downto([index - 12, 0].max) do |current|
        match = LOCATION.match(lines[current])
        return [match[1], match[2]] if match
      end
      nil
    end

    # The overload report of one call: the nearby lines for the same source line.
    def same_position_block(lines, index)
      location = location_before(lines, index)
      return [] if location.nil?

      prefix = "#{location[0]}:#{location[1]}:"
      first = [index - 12, 0].max
      lines[first..index].select { |line| line.include?(prefix) }
    end
  end
end

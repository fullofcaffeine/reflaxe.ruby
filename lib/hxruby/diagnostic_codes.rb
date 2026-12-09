# frozen_string_literal: true

require "json"

module HXRuby
  # The stable diagnostic codes of RailsHx (`RHX1001`, ...).
  #
  # `diagnostic_codes.json` next to this file is the one table of codes. This
  # module reads it for the Rake tasks. The Haxe constants in
  # `src/reflaxe/ruby/rails/RailsDiagnosticCodes.hx` and the table in
  # `docs/diagnostic-codes.md` are generated from the same file, and
  # `npm run test:diagnostic-codes` fails when they differ from it.
  #
  # A code never changes its meaning and is never reused. The table covers a
  # first set of diagnostics; a message that has no entry has no code.
  #
  # A code reaches a reader in one of three ways, by the `origin` of its entry:
  #
  # - `compiler`: the Haxe message starts with the tag `[RHX2001] `.
  # - `hint`: HXRuby::DiagnosticHints gives the code with its hint.
  # - `hxruby`: the text of a Rake task or generator message matches the
  #   `pattern` of the entry. A `file` group in the pattern names the file.
  module DiagnosticCodes
    PATH = File.expand_path("diagnostic_codes.json", __dir__)
    FORMAT = /\ARHX\d{4}\z/
    # The tag at the start of a compiler message.
    TAG = /\A\[(RHX\d{4})\] /

    Entry = Struct.new(:code, :name, :origin, :summary, :pattern, keyword_init: true)

    module_function

    def all
      @all ||= JSON.parse(File.read(PATH)).fetch("codes").map do |row|
        Entry.new(
          code: row.fetch("code"),
          name: row.fetch("name"),
          origin: row.fetch("origin"),
          summary: row.fetch("summary"),
          pattern: row["pattern"] && Regexp.new(row["pattern"])
        ).freeze
      end.freeze
    end

    # The code of the entry with this name. An unknown name is a programming
    # error, so it raises.
    def code(name)
      (@by_name ||= all.to_h { |entry| [entry.name, entry.code] }).fetch(name)
    end

    def known?(code)
      (@known ||= all.map(&:code)).include?(code)
    end

    # Splits a compiler message into its code and its text. A message without
    # a tag, or with a tag that the table does not list, keeps its text.
    def untag(message)
      match = TAG.match(message)
      return [nil, message] unless match && known?(match[1])

      [match[1], match.post_match]
    end

    # The code and the file of a Rake task or generator message, or nils.
    def classify(message)
      all.each do |entry|
        next if entry.pattern.nil?

        match = entry.pattern.match(message)
        next if match.nil?

        return [entry.code, match.names.include?("file") ? match[:file] : nil]
      end
      [nil, nil]
    end
  end
end

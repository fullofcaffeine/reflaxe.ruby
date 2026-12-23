# frozen_string_literal: true

require "json"
require_relative "diagnostic_codes"
require_relative "diagnostic_hints"

module HXRuby
  # Machine-readable diagnostics for the `hxruby:*` Rake tasks.
  #
  # With `FORMAT=json`, a task prints one JSON document on standard output in
  # place of its text. This module owns that document: it turns the text of
  # the Haxe compiler and the messages of the Rake tasks into diagnostics with
  # a file, a line, a range, a message, a stable code and a hint.
  #
  # The document is a contract for coding agents and editors. Its shape is
  # `docs/hxruby-diagnostics.schema.json`, and `SCHEMA_VERSION` changes only
  # with an incompatible change of that shape. `docs/diagnostic-codes.md`
  # explains the fields and lists the codes.
  #
  # Haxe 4.3 has no structured error output, so the compiler text is parsed.
  # The parser reads the default (`classic`) report format, the `indent`
  # format and `-D message.reporting=pretty`. Text that it does not know is
  # never dropped from a failed build: see `Parser.parse`.
  module Diagnostics
    SCHEMA_VERSION = 1
    SEVERITIES = %w[error warning info].freeze
    # `haxe`: the Haxe compiler wrote the message. `hxruby`: a Rake task did.
    SOURCES = %w[haxe hxruby].freeze

    module_function

    # One diagnostic as the Hash that the document holds. Every key is always
    # present; a value that is not known is nil.
    def diagnostic(severity:, source:, message:, code: nil, file: nil, line: nil, column: nil, end_line: nil, end_column: nil, hint: nil)
      {
        "severity" => severity,
        "source" => source,
        "code" => code,
        "file" => file,
        "line" => line,
        "column" => column,
        "endLine" => end_line,
        "endColumn" => end_column,
        "message" => message,
        "hint" => hint
      }
    end

    # A message of a Rake task or generator. Its code and file come from the
    # code table when the text matches an entry.
    def task_diagnostic(message, severity: "error")
      code, file = HXRuby::DiagnosticCodes.classify(message)
      diagnostic(severity: severity, source: "hxruby", message: message, code: code, file: file)
    end

    # Reads the error output of one `haxe` run.
    module Parser
      ANSI = HXRuby::DiagnosticHints::ANSI
      # `path/File.hx:12: characters 3-9`, `character 3` or `lines 12-14`.
      POSITION = /(.+?\.hx):(\d+): (?:characters (\d+)-(\d+)|character (\d+)|lines (\d+)-(\d+))/
      CLASSIC = /\A(\s*)#{POSITION} : (.*)\z/
      # Haxe prints ` ERROR  path` with colours and `[ERROR] path` without.
      # An error without a source position has `(unknown position)`.
      PRETTY_HEADER = /\A\s*\[?(ERROR|WARNING|INFO)\]?\s+(?:#{POSITION}|\(unknown position\))\s*\z/
      # A source line of the excerpt; `-` stands for lines that Haxe left out.
      PRETTY_SOURCE = /\A\s*(?:\d+|-) \|/
      PRETTY_TEXT = /\A\s*\|\s?(.*)\z/
      PRETTY_MARKER = /\A\s*\^+\s*\z/
      WARNING = /\AWarning : /
      # The default format repeats the position for each following line of
      # one message and starts the text with `... `.
      CONTINUATION = /\A\.\.\. /
      # The first and the last error of the report for a failed overload.
      OVERLOAD_START = "Could not find a suitable overload, reasons follow"
      OVERLOAD_END = "End of overload failure reasons"

      module_function

      # The diagnostics of one `haxe` run, in output order.
      #
      # `failed` says that the run had a non-zero status. A failed run always
      # gives at least one error: when the parser finds none (a missing main
      # class or a bad command line in the default format), the whole text
      # becomes one error without a file.
      #
      # A line of the default format that has no position is a diagnostic
      # only when it starts with a code tag. Other such lines are ignored,
      # because a build can print anything on its error stream. The pretty
      # format marks an error without a position, so it is always read.
      def parse(output, failed:, root: Dir.pwd)
        lines = output.to_s.gsub(ANSI, "").lines.map(&:chomp)
        found = scan(lines)
        attach_hints(found, output, root)
        diagnostics = fold_overloads(found).map { |entry| finish(entry) }
        if failed && diagnostics.none? { |entry| entry["severity"] == "error" }
          text = lines.map(&:strip).reject(&:empty?).join("\n")
          diagnostics << Diagnostics.diagnostic(severity: "error", source: "haxe", message: text) unless text.empty?
        end
        diagnostics
      end

      # Each entry is a Hash with the position, the message lines and the
      # range of output lines (`first`..`last`) that the diagnostic covers.
      def scan(lines)
        found = []
        pretty = nil
        lines.each_with_index do |line, index|
          if (match = PRETTY_HEADER.match(line))
            pretty = entry(match, 2, match[1].downcase, index)
            found << pretty
          elsif pretty && (PRETTY_SOURCE.match?(line) || line.strip.empty?)
            pretty[:last] = index unless line.strip.empty?
          elsif pretty && (match = PRETTY_TEXT.match(line))
            pretty[:last] = index
            pretty[:text] << match[1] unless match[1].strip.empty? || PRETTY_MARKER.match?(match[1])
          elsif (match = CLASSIC.match(line))
            pretty = nil
            classic(found, match, index)
          elsif HXRuby::DiagnosticCodes.untag(line).first
            pretty = nil
            found << entry(nil, 0, "error", index).merge(text: [line])
          else
            pretty = nil
          end
        end
        found
      end

      def classic(found, match, index)
        text = match[9]
        previous = found.last
        # A following line of the same message: `... text` in the default
        # format, an indented line in the `indent` format.
        if previous && (CONTINUATION.match?(text) || !match[1].empty?)
          previous[:text] << text.sub(CONTINUATION, "")
          previous[:last] = index
          return
        end

        severity = WARNING.match?(text) ? "warning" : "error"
        current = entry(match, 2, severity, index)
        current[:text] << text.sub(WARNING, "")
        found << current
      end

      # `offset` is the index of the first group of POSITION in `match`. A nil
      # `match`, or one without a file, gives an entry without a position.
      def entry(match, offset, severity, index)
        file, line, first, last, single, _first_line, end_line = match ? match.captures[(offset - 1), 7] : []
        {
          severity: severity,
          file: file,
          line: line&.to_i,
          column: (first || single)&.to_i,
          end_line: (end_line || line)&.to_i,
          end_column: (last || single)&.to_i,
          text: [],
          first: index,
          last: index,
          hint: nil,
          hint_code: nil
        }
      end

      # A hint belongs to the diagnostic that covers its output line.
      def attach_hints(found, output, root)
        HXRuby::DiagnosticHints.entries(output, root: root).each do |hint|
          owner = found.find { |entry| (entry[:first]..entry[:last]).cover?(hint.index) }
          next if owner.nil? || owner[:hint]

          owner[:hint] = hint.text
          owner[:hint_code] = hint.code
        end
      rescue StandardError
        # A hint is an addition and must not stop the report.
        nil
      end

      # Haxe reports one wrong argument of an overloaded function, such as a
      # column typo in `where`, as many errors: one for each overload, with the
      # cause between them. When a hint knows the cause, the report becomes one
      # diagnostic at the position of the cause. Its message starts with the
      # cause and keeps the rest of the report after it.
      def fold_overloads(found)
        folded = []
        rest = found.dup
        until rest.empty?
          report = overload_report(rest)
          rest = rest.drop(report.length)
          cause = report.find { |entry| entry[:hint] }
          if cause && report.length > 1
            others = report.reject { |entry| entry.equal?(cause) }
            folded << cause.merge(text: cause[:text] + others.flat_map { |entry| entry[:text] })
          else
            folded.concat(report)
          end
        end
        folded
      end

      # The entries of the overload report that `entries` starts with, or only
      # the first entry. A report can contain the report of an inner call.
      def overload_report(entries)
        depth = 0
        entries.each_with_index do |entry, index|
          depth += 1 if entry[:text].first == OVERLOAD_START
          depth -= 1 if entry[:text].first == OVERLOAD_END
          return entries.first(index + 1) if depth <= 0
        end
        entries.first(1)
      end

      def finish(entry)
        code, first_line = HXRuby::DiagnosticCodes.untag(entry[:text].first.to_s)
        message = [first_line, *entry[:text].drop(1)].join("\n")
        Diagnostics.diagnostic(
          severity: entry[:severity],
          source: "haxe",
          message: message,
          code: code || entry[:hint_code],
          file: entry[:file],
          line: entry[:line],
          column: entry[:column],
          end_line: entry[:end_line],
          end_column: entry[:end_column],
          hint: entry[:hint]
        )
      end
    end

    # Collects the diagnostics of one task run and writes the document.
    class Report
      attr_reader :task, :diagnostics

      def initialize(task:, root: Dir.pwd)
        @task = task
        @root = root
        @diagnostics = []
      end

      # The error output of one `haxe` run.
      def add_compiler_output(output, failed:)
        @diagnostics.concat(Parser.parse(output, failed: failed, root: @root))
      end

      # A message of a Rake task, without its `[hxruby...]` prefix.
      def add_message(message, severity: "error")
        @diagnostics << Diagnostics.task_diagnostic(message, severity: severity)
      end

      def add(**fields)
        @diagnostics << Diagnostics.diagnostic(**fields)
      end

      def errors?
        @diagnostics.any? { |entry| entry["severity"] == "error" }
      end

      def to_h(ok:)
        {
          "schemaVersion" => SCHEMA_VERSION,
          "tool" => "hxruby",
          "task" => @task,
          "ok" => ok,
          "diagnostics" => @diagnostics
        }
      end

      # The document: one line of JSON.
      def to_json(ok:)
        JSON.generate(to_h(ok: ok))
      end
    end
  end
end

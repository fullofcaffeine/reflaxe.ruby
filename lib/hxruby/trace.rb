# frozen_string_literal: true

require "json"
require_relative "source_map"

module HXRuby
  # `rake hxruby:trace`: adds Haxe positions to a trace that a person or a coding
  # agent has as text, for example from a log or a CI job.
  #
  # The text stays as it is. Each generated file with a line gets the Haxe place
  # behind it. `FORMAT=json` prints one document, which docs/debugging.md
  # describes: a list of the generated lines that the text names, each with
  # its Haxe place, or with the reason why there is none.
  class Trace
    SCHEMA_VERSION = 1

    PLACES = ["tmp/hxruby/source_map.json", "hxruby/source_map.json"].freeze

    # The map of the first output directory that has one, or nil.
    def self.map_in(directories)
      paths = directories.flat_map { |directory| PLACES.map { |place| File.join(directory, place) } }
      path = paths.find { |candidate| File.file?(candidate) }
      path && SourceMap.new(path)
    end

    def initialize(map)
      @map = map
    end

    def text(trace)
      @map.replace(trace) { |_path, _line, answer, found| "#{found} (#{answer.position})" if answer.position }
    end

    def json(trace)
      frames = []
      @map.replace(trace) do |path, line, answer, _found|
        frames << {
          "ruby" => { "file" => path, "line" => line },
          "haxe" => answer.position && { "file" => answer.position.file, "line" => answer.position.line },
          "reason" => answer.reason
        }
        nil
      end
      JSON.generate("schemaVersion" => SCHEMA_VERSION, "tool" => "hxruby", "task" => "hxruby:trace", "ok" => true, "frames" => frames)
    end
  end
end

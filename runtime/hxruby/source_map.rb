# frozen_string_literal: true

# SPDX-License-Identifier: MIT
# Copyright (c) 2026 fullofcaffeine and the reflaxe.ruby contributors.
# Licence text: https://github.com/fullofcaffeine/reflaxe.ruby/blob/main/LICENSE-OUTPUT.md

require "digest"
require "json"

module HXRuby
  # Finds the Haxe line behind a line of generated Ruby or ERB.
  #
  # The compiler writes the map (src/reflaxe/ruby/compiler/RubySourceMap.hx):
  # tmp/hxruby/source_map.json in a Rails app, hxruby/source_map.json in pure
  # Ruby output. The hxruby gem uses this class for the Rails error page, the
  # log and `rake hxruby:trace`. Pure Ruby output with a map has its own copy.
  #
  # The answer is for a person who looks for an error, so two rules hold:
  #
  # - Nothing here raises. Without a map, or with one that cannot be read, the
  #   Ruby line stays as it is.
  # - No position is better than a wrong one. The map has the SHA-256 of each
  #   file. After an edit of the file, or a compile that wrote no map, the entry
  #   does not count.
  #
  # No method changes an exception or its backtrace.
  class SourceMap
    VERSION = 1

    # A place in a Haxe file. The path starts at the directory of the compile.
    Position = Struct.new(:file, :line) do
      def to_s
        "#{file}:#{line}"
      end
    end

    # What the map says about one Ruby line. `reason` says why `position` is nil:
    # no_map, unknown_file, file_missing, file_changed or no_position.
    Answer = Struct.new(:position, :reason)

    # A frame of a backtrace: path, line, and the method or the end of the text.
    FRAME = /\A(.+?\.(?:rb|erb)):(\d+)(?=:|\z)/

    # In any text: a color code, a frame that Rails names after its gem, or a
    # path with a line. Only the last one gets a position, and only once.
    IN_TEXT = /\e\[[\d;]*m|\S+ \(\d[^()\s]*\) \S+|([^\s:'"`()\[\]<>\e]+\.(?:rb|erb)):(\d+)(?!\d)(?! \([^()\n]+:\d+\))/

    State = Struct.new(:stamp, :root, :files, :checked)
    private_constant :State

    @loaded = []

    class << self
      # The maps of the pure Ruby outputs in this process.
      attr_reader :loaded

      # Connects the map in `directory`, the hxruby directory of an output, with
      # `haxe.CallStack` and with an error that ends the program.
      def install(directory)
        path = File.join(directory, "source_map.json")
        return unless File.file?(path)

        if @loaded.empty?
          HXRuby.singleton_class.prepend(StackFrames)
          at_exit { report_uncaught($!) }
        end
        @loaded << new(path)
      end

      private

      # Ruby prints the error itself, after this. A program that only requires
      # the output keeps its own way to report errors.
      def report_uncaught(error)
        return if error.nil? || error.is_a?(SystemExit) || error.is_a?(SignalException)

        script = File.dirname(File.realpath($PROGRAM_NAME))
        map = @loaded.find { |candidate| candidate.root == script }
        frames = map ? map.positions(error.backtrace) : []
        return if frames.empty?

        $stderr.puts("Haxe positions of the error below:", frames.map { |ruby, haxe| "  #{haxe} (#{ruby})" })
      rescue StandardError
        nil
      end
    end

    # `HXRuby.stack_frames` with Haxe files and lines, which `haxe.CallStack` returns.
    module StackFrames
      def stack_frames(lines)
        super.each do |frame|
          found = SourceMap.loaded.lazy.filter_map { |map| map.position(frame["file"], frame["line"]) }.first
          frame.merge!("file" => found.file, "line" => found.line) if found
        end
      end
    end

    def initialize(path)
      @path = path
    end

    def exist?
      File.file?(@path)
    end

    # The directory of the output, or nil without a map that can be read.
    def root
      state&.root
    end

    # The Position of a Ruby line, or nil. `file` is absolute, or relative to the output.
    def position(file, line)
      answer(file, line).position
    end

    def answer(file, line)
      current = state
      return Answer.new(nil, "no_map") if current.nil?

      key = key_of(current, file)
      entry = current.files[key]
      return Answer.new(nil, "unknown_file") if entry.nil?

      reason = refusal(current, key, entry)
      return Answer.new(nil, reason) if reason

      _, haxe_line, source = entry.fetch("lines").bsearch { |mapped| line <=> mapped[0] }
      name = haxe_line && entry.fetch("sources")[source || 0]
      name ? Answer.new(Position.new(name, haxe_line), nil) : Answer.new(nil, "no_position")
    rescue StandardError
      Answer.new(nil, "no_map")
    end

    # One frame with its Haxe position behind the Ruby line:
    # `app/models/todo.rb:42 (src/models/Todo.hx:17):in 'Todo#trim'`.
    # The Ruby path stays first, so editors and tools still find it.
    def annotate(frame)
      match = FRAME.match(frame)
      found = match && position(match[1], match[2].to_i)
      found ? "#{match[0]} (#{found})#{match.post_match}" : frame
    rescue StandardError
      frame
    end

    # `[ruby line, Position]` for each frame of a backtrace that has a position.
    def positions(backtrace)
      (backtrace || []).filter_map do |frame|
        match = FRAME.match(frame)
        found = match && position(match[1], match[2].to_i)
        [match[0].delete_prefix("#{root}/"), found] if found
      end
    end

    # Yields the path, the line and the Answer of each generated file that
    # `text` names. A path of another machine counts by its end:
    # /srv/app/models/todo.rb is app/models/todo.rb. The block returns the new
    # text, or nil to keep it.
    def replace(text)
      text.gsub(IN_TEXT) do |found|
        path = Regexp.last_match(1)
        line = Regexp.last_match(2).to_i
        key = path && key_in_text(path)
        (yield(path, line, answer(key, line), found) if key) || found
      end
    end

    private

    # The map as it is on the disk now: a watcher writes it again after an edit.
    def state
      stat = File.stat(@path)
      stamp = [stat.mtime, stat.size]
      return @state if @state && @state.stamp == stamp

      text = File.read(@path, encoding: Encoding::UTF_8)
      map = JSON.parse(text)
      readable = text.valid_encoding? && map.is_a?(Hash) && map["version"] == VERSION && map["files"].is_a?(Hash)
      root = readable && File.realpath(File.join(File.dirname(@path), map.fetch("root")))
      @state = readable ? State.new(stamp, root, map["files"], {}) : nil
    rescue StandardError
      @state = nil
    end

    def key_of(current, file)
      return file.delete_prefix("./") unless file.start_with?("/")
      return file.delete_prefix("#{current.root}/") if file.start_with?("#{current.root}/")

      # Ruby keeps the path that the program was started with, which can be a link.
      File.realpath(file).delete_prefix("#{current.root}/")
    rescue SystemCallError
      file
    end

    def key_in_text(path)
      current = state
      return nil if current.nil?

      key = key_of(current, path)
      return key if current.files.key?(key)
      return nil if path.include?("/gems/")

      current.files.keys.select { |name| path.end_with?("/#{name}") }.max_by(&:length)
    end

    # Why the entry does not describe the file on the disk, or nil. A file is
    # read again only when its time or size changed.
    def refusal(current, key, entry)
      path = File.join(current.root, key)
      stat = File.stat(path)
      stamp = [stat.mtime, stat.size]
      known = current.checked[key]
      if known.nil? || known[0] != stamp
        known = [stamp, Digest::SHA256.file(path).hexdigest == entry["sha256"]]
        current.checked[key] = known
      end
      known[1] ? nil : "file_changed"
    rescue SystemCallError
      "file_missing"
    end
  end unless const_defined?(:SourceMap, false)

  SourceMap.install(__dir__)
end

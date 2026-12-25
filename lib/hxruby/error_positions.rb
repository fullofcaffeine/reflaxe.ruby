# frozen_string_literal: true

require "delegate"
require_relative "source_map"

module HXRuby
  # Shows the Haxe line of generated Ruby and ERB where Rails shows an error.
  #
  # The railtie calls `install` in development and in tests only. Production
  # never loads this file.
  #
  # One filter of `Rails.backtrace_cleaner` serves the log, `rails test` and the
  # error page of Rails 7. Rails shows
  #
  #   app/models/todo.rb:42 (src/models/Todo.hx:17):in 'Todo#trim_text'
  #
  # The error page of Rails 8 prints each frame without the cleaner, so
  # `ErrorPage` adds the position there. Without a map, both change nothing.
  # The exception and its backtrace stay as Ruby made them.
  module ErrorPositions
    MAP = "tmp/hxruby/source_map.json"

    module_function

    def install(root:, cleaner:)
      map = SourceMap.new(File.join(root.to_s, MAP))
      cleaner.add_filter { |frame| map.annotate(frame) }
      ErrorPage.map = map
      ActiveSupport.on_load(:action_dispatch_request) do
        ActionDispatch::ExceptionWrapper.prepend(ErrorPage) if ActionDispatch::ExceptionWrapper.method_defined?(:traces)
      end
    end

    # Adds the positions to the frames that the error page lists.
    module ErrorPage
      class << self
        attr_accessor :map
      end

      def traces
        super.each_value do |frames|
          frames.each { |frame| frame[:trace] = ErrorPage.annotated(frame[:trace]) }
        end
      end

      def self.annotated(frame)
        text = frame.to_s
        shown = map.annotate(text)
        shown == text ? frame : Frame.new(frame, shown)
      rescue StandardError
        frame
      end
    end

    # A frame that prints as `text`. Rails still reads its path and its line.
    class Frame < SimpleDelegator
      def initialize(frame, text)
        super(frame)
        @text = text
      end

      def to_s
        @text
      end

      def as_json(*)
        @text
      end
    end
  end
end

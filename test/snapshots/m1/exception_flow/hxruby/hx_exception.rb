# frozen_string_literal: true

# SPDX-License-Identifier: MIT
# Copyright (c) 2026 fullofcaffeine and the reflaxe.ruby contributors.
# Licence text: https://github.com/fullofcaffeine/reflaxe.ruby/blob/main/LICENSE-OUTPUT.md

# One Ruby process can load two copies of this file, as of hxruby/core.rb:
# the copy stops here when the class in use came from a file with the same
# text, and warns once and replaces it when the text differs. See "Two
# Outputs In One Process" in docs/getting-started.md.
if defined?(::HxException.caught) && (loaded = ::HxException.method(:caught).source_location&.first) && loaded != __FILE__
  return if (File.binread(loaded) rescue nil) == File.binread(__FILE__)

  warn("hxruby: this process loads two different hxruby exception classes:\n  #{loaded}\n  #{__FILE__}\n" \
       "The second replaces the first, so code compiled with one runs on the other. Give each library\n" \
       "its own -D reflaxe_ruby_namespace_root=<Module> (docs/getting-started.md, \"Two Outputs In One Process\").")
end

# Ruby class behind Haxe's `haxe.Exception` (std/ruby/_std/haxe/Exception.hx).
# It is an ordinary StandardError, so `raise`, `rescue`, `retry_on`, and Ruby
# callers treat Haxe exceptions and their subclasses like any other error.
class HxException < StandardError
  # Haxe's `previous` is an explicit constructor argument. Ruby's `cause` is
  # set implicitly at the raise site, so the two stay separate.
  attr_reader :previous

  # Haxe's `catch (error:haxe.Exception)` is a wildcard catch whose binding
  # must expose the haxe.Exception API even when Ruby raised a native error
  # or Haxe threw a value that is not an exception. A native error keeps its
  # message and backtrace; the adapter remembers it as `native` so an explicit
  # Haxe rethrow can raise the original object again.
  def self.caught(value)
    return value if value.is_a?(HxException)

    if value.is_a?(::Exception)
      adapter = new(value.message, nil, value)
      adapter.set_backtrace(value.backtrace) if value.backtrace
      return adapter
    end

    HxValueException.new(value, nil, value)
  end

  # Haxe can throw any value, but Ruby can raise only exception objects. Keep
  # an existing native error intact, unwrap a `caught` adapter back to its
  # original native error, and carry every other value in HxValueException.
  # Explicit rethrows therefore preserve identity, cause, and backtrace.
  def self.wrap(value)
    if value.is_a?(HxException)
      native = value.native
      return native.is_a?(::Exception) ? native : value
    end
    return value if value.is_a?(::Exception)

    HxValueException.new(value, nil, value)
  end

  # `haxe.Exception.thrown` is the Haxe std name for the same boundary.
  def self.thrown(value)
    wrap(value)
  end

  def initialize(message = nil, previous = nil, native = nil)
    super(message)
    @previous = previous
    @native = native
  end

  # The target value behind this exception: the adapted native error, the
  # thrown non-exception value, or the exception itself.
  def native
    @native.nil? ? self : @native
  end

  # Haxe `catch (e:Dynamic)` binds this value. Only HxValueException differs.
  def unwrap
    native
  end

  # Haxe property access lowers `error.message` to `get_message()` so a Haxe
  # subclass can override the accessor. These bridges keep the typed
  # haxe.Exception surface structural without monkey-patching Ruby errors.
  def get_message
    message
  end

  def get_previous
    previous
  end

  def get_native
    native
  end

  # Ruby backtraces are not translated to `haxe.CallStack` items. The stack
  # is an empty CallStack, so Haxe code that reads it keeps working; use
  # `backtrace` for the Ruby frames.
  def get_stack
    []
  end

  # `Std.string(error)` and `error.toString()` are the message, as in Haxe.
  def to_string
    get_message
  end

  # Mirrors `haxe.CallStack.exceptionToString` with empty stacks: the oldest
  # `previous` first, then each wrapping exception.
  def details
    return "Exception: #{to_string}" if get_previous.nil?

    result = +""
    error = self
    until error.nil?
      result = "Exception: #{error.get_message}#{"\n\nNext " unless result.empty?}#{result}"
      error = error.get_previous
    end
    result
  end
end

# Ruby class behind `haxe.ValueException`: the carrier for a thrown value that
# is not an exception (`throw "text"`, `throw 42`, `throw SomeEnum.Value`).
class HxValueException < HxException
  attr_reader :value

  def initialize(value, previous = nil, native = nil)
    super(self.class.message_for(value), previous, native)
    @value = value
  end

  def unwrap
    value
  end

  def self.message_for(value)
    defined?(HXRuby) ? HXRuby.stringify(value) : value.to_s
  end
end

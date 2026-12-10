# Ruby side of examples/ruby_interop: an ordinary Ruby module that the
# `RubyInterop` extern in Main.hx describes for Haxe.
#
# Nothing here knows about Haxe. `npm run test:ruby-interop` copies this
# directory next to the generated main.rb, which loads it with
# `require_relative "./support/ruby_interop"`.
module RubyInterop
  def self.describe(name:, count:)
    "#{name}:#{count}"
  end

  # `label_text:` is optional. Haxe calls it `label` (field-level `@:native`).
  # Any other keyword is an error, so a wrong Ruby label fails the run.
  def self.describe_optional(name:, count:, **options)
    unknown = options.keys - [:label_text]
    raise ArgumentError, "unknown keyword: #{unknown.inspect}" unless unknown.empty?

    label = options.key?(:label_text) ? options[:label_text].inspect : "missing"
    "#{name}:#{count}:#{label}"
  end

  def self.describe_details(name:, tags:, count:)
    "#{name}:#{count}:#{tags.join('|')}"
  end

  def self.each(values)
    values.each { |value| yield value }
  end

  def self.with_options(values, prefix:, tags:, count:)
    values.each { |value| yield value }
  end

  # Reports a non-Symbol argument, so a String sent where the extern declares
  # `ruby.Symbol` changes the output and fails the run.
  def self.accept_symbol(value)
    value.is_a?(Symbol) ? value.to_s : "not-symbol"
  end
end

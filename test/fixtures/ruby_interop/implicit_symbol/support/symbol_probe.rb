# Ruby side of the implicit_symbol fixture. Each method reports the Ruby class
# that it received, so a String sent where the extern declares `ruby.Symbol`
# prints `String:...` and fails the expected stdout.
module SymbolProbe
  def self.kind(value)
    "#{value.class}:#{value}"
  end

  def self.tags(tags:)
    tags.map { |tag| kind(tag) }.join("|")
  end

  def self.string_kind(value)
    kind(value)
  end
end

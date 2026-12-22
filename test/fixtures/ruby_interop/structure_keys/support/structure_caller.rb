# Ruby side of the structure_keys fixture: a Ruby caller that passes its own
# Hash, with Symbol keys, to generated methods that take a Haxe structure.
# An error is printed by class name, so the expected stdout does not
# depend on the error text of a Ruby version.
module StructureCaller
  def self.run
    draft = { title: "symbol", priority: 2 }
    puts StructureKeys.describe(draft)
    puts attempt { StructureKeys.bump(draft) }
    puts StructureKeys.describe(draft)
    puts attempt { StructureKeys.describe(nil) }
    writes
    reflection
  end

  # The Ruby owner of each Hash looks at its own keys after each write.
  def self.writes
    draft = { title: "symbol", priority: 2 }
    puts "symbols: #{attempt { StructureKeys.rewrite(draft) }} #{keys(draft)}"
    both = { title: "ruby", "title" => "haxe", "priority" => 4 }
    puts "both: #{attempt { StructureKeys.rewrite(both) }} #{keys(both)}"
    indifferent = CallerHash.new.merge!("title" => "own", "priority" => 6)
    puts "subclass: #{attempt { StructureKeys.rewrite(indifferent) }} #{keys(indifferent)}"
    ticket = { draft: { title: "nested", priority: 1 } }
    puts "nested: #{attempt { StructureKeys.rewrite_nested(ticket) }} #{keys(ticket[:draft])}"
    puts "frozen: #{attempt { StructureKeys.rewrite({ title: "a", priority: 1 }.freeze) }}"
  end

  def self.reflection
    draft = { title: "symbol", priority: 2, locked: true }
    puts "untyped: #{StructureKeys.rewrite_untyped(draft)} #{keys(draft)}"
    puts "assign: #{%w[title locked isLocked].map { |name| StructureKeys.assign(draft, name, "in") }.join(" ")} #{keys(draft)}"
    puts "text: #{StructureKeys.text({ title: "t", priority: 1 })}"
    both = { title: 1, "title" => 2, "other" => 3 }
    puts "delete: #{StructureKeys.remove(draft, "title")} #{keys(draft)}"
    puts "delete both: #{StructureKeys.remove(both, "title")} #{keys(both)}"
  end

  # Each key with its class. `inspect` text depends on the Ruby version.
  def self.keys(hash)
    hash.map { |key, value| "#{key.is_a?(Symbol) ? ":" : ""}#{key}=#{value}" }.join(",")
  end

  # A Hash that finds a String key by its Symbol too, as
  # ActiveSupport::HashWithIndifferentAccess does. Its keys stay Strings.
  class CallerHash < Hash
    def [](key) = super(key.to_s)
    def []=(key, value)
      super(key.to_s, value)
    end

    def key?(key) = super(key.to_s)
    def delete(key) = super(key.to_s)
  end

  def self.attempt
    yield
  rescue NoMethodError, FrozenError => error
    error.class.name
  end
end

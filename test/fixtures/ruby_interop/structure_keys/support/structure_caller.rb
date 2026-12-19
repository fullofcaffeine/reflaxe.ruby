# Ruby side of the structure_keys fixture: a Ruby caller that passes its own
# Hash, with Symbol keys, to generated methods that take a Haxe structure.
# A NoMethodError is printed by class name, so the expected stdout does not
# depend on the error text of a Ruby version.
module StructureCaller
  def self.run
    draft = { title: "symbol", priority: 2 }
    puts StructureKeys.describe(draft)
    puts attempt { StructureKeys.bump(draft) }
    puts StructureKeys.describe(draft)
    puts attempt { StructureKeys.describe(nil) }
  end

  def self.attempt
    yield
  rescue NoMethodError
    "NoMethodError"
  end
end

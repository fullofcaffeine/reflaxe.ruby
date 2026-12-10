# Ruby side of the require_registry fixture. It uses `JSON` without requiring
# "json", so the run fails unless the generated loader required it first.
# (`to_set` needs "set" only before Ruby 3.2, which autoloads `Set`.)
module JsonKeys
  def self.count(text)
    JSON.parse(text).keys.to_set.size
  end
end

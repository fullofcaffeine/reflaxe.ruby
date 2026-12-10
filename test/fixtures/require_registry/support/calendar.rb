# Ruby side of the require_registry fixture. It does not require "date"
# itself: the generated loader must have required it before this file.
module Calendar
  def self.iso_date(year, month, day)
    Date.new(year, month, day).iso8601
  end
end

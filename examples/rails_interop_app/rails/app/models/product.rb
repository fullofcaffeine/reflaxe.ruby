# Hand-written Rails model. `models/Product.hx` is its typed contract, and
# RailsHx neither generates nor changes this file.
class Product < ApplicationRecord
  validates :name, presence: true
  before_save { self.name = name.squish }

  def display_price
    LegacyPriceFormatter.call(price_cents)
  end
end

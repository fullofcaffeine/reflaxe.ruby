class Author < ApplicationRecord
  include Notable

  alias_attribute :pen_name, :name
  attribute :score, :integer

  has_many :books
  has_and_belongs_to_many :shelves
  has_one :first_book, class_name: "Book", foreign_key: :writer_id
  has_one_attached :portrait
end

class Book < ApplicationRecord
  belongs_to :author, optional: true
  belongs_to :editor, class_name: "Author"
  belongs_to :writer, class_name: "Author", optional: true
  has_one :notes, class_name: "Note", as: :subject
  has_many :loans, class_name: "Loan"
end

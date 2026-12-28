module Notable
  extend ActiveSupport::Concern

  included do
    has_many :notes, as: :subject
  end
end

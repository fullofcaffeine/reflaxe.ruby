# The Rails app owns its factories. The generated tests only call them.
require "factory_bot"

FactoryBot.define do
  factory :card do
    title { "From Ruby" }

    trait :assigned do
      assigned_to { "Lee" }
    end
  end
end

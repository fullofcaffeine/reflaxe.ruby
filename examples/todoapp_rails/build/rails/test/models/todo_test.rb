require "test_helper"

class TodoTest < ActiveSupport::TestCase
  test "incomplete returns incomplete todos" do
    user = create_user!(name: "owner", email: "owner@example.test", role: "admin")
    Todo.create!(title: "ship ruby", is_completed: false, user: user)
    Todo.create!(title: "done", is_completed: true, user: user)

    assert_equal ["ship ruby"], Todo.incomplete.map(&:title)
  end

  test "validates required title" do
    user = create_user!(name: "owner", email: "owner-title@example.test", role: "admin")
    todo = Todo.new(user: user, notes: "missing title", is_completed: false)

    assert_not todo.valid?
    assert_includes todo.errors[:title], "can't be blank"
  end

  test "priority defaults to zero and rejects negative values" do
    user = create_user!(name: "owner", email: "owner-priority@example.test", role: "admin")

    assert_equal 0, Todo.create!(title: "default priority", user: user).priority

    todo = Todo.new(title: "negative priority", user: user, priority: -1)
    assert_not todo.valid?
    assert_includes todo.errors[:priority], "must be greater than or equal to 0"
  end

  test "open_for lists one user's open todos by priority, then title" do
    user = create_user!(name: "owner", email: "owner-open@example.test", role: "admin")
    other_user = create_user!(name: "other", email: "other-open@example.test", role: "member")
    Todo.create!(title: "b later", user: user)
    Todo.create!(title: "a later", user: user)
    Todo.create!(title: "urgent", priority: 5, user: user)
    Todo.create!(title: "finished", priority: 9, is_completed: true, user: user)
    Todo.create!(title: "someone else", priority: 9, user: other_user)

    assert_equal ["urgent", "a later", "b later"], Todo.open_for(user.id).map(&:title)
  end

  test "belongs to a user and user has many todos" do
    user = create_user!(name: "owner", email: "owner-association@example.test", role: "admin")
    todo = Todo.create!(title: "owned task", user: user)

    assert_equal user, todo.user
    assert_includes user.todos, todo
  end
end

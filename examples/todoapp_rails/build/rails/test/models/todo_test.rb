require "test_helper"

class TodoTest < ActiveSupport::TestCase
  test "validates required title" do
    user = create_user!(name: "owner", email: "owner-title@example.test", role: "admin")
    todo = Todo.new(user: user, notes: "missing title", is_completed: false)

    assert_not todo.valid?
    assert_includes todo.errors[:title], "can't be blank"
  end

  # The browser counts with the same function, so an emoji is one character on both sides.
  test "validates the length of the title in characters" do
    user = create_user!(name: "owner", email: "owner-title-length@example.test", role: "admin")

    assert Todo.new(user: user, title: "x" * 120).valid?
    assert Todo.new(user: user, title: "\u{1F680}" * 120).valid?
    todo = Todo.new(user: user, title: "\u{1F680}" * 121)
    assert_not todo.valid?
    assert_equal ["is too long (maximum is 120 characters)"], todo.errors[:title]
  end

  # `Todo.priority` is a Haxe `Priority` over an integer column. Typed Haxe code
  # cannot send an unknown name, so this test posts one from Ruby.
  test "priority is a Rails enum over the integer column" do
    user = create_user!(name: "owner", email: "owner-priority@example.test", role: "admin")

    assert_equal({ "normal" => 0, "high" => 1, "urgent" => 2 }, Todo.priorities)
    todo = Todo.create!(title: "urgent work", priority: "urgent", user: user)
    assert_equal 2, Todo.connection.select_value("SELECT priority FROM todos WHERE id = #{todo.id}")

    todo.priority = "someday"
    assert_not todo.valid?
    assert_includes todo.errors[:priority], "is not included in the list"
  end

  test "belongs to a user and user has many todos" do
    user = create_user!(name: "owner", email: "owner-association@example.test", role: "admin")
    todo = Todo.create!(title: "owned task", user: user)

    assert_equal user, todo.user
    assert_includes user.todos, todo
  end
end

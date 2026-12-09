require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "validates required name" do
    user = User.new(email: "missing-name@example.test", password: USER_PASSWORD, password_confirmation: USER_PASSWORD)

    assert_not user.valid?
    assert_includes user.errors[:name], "can't be blank"
  end

  test "exposes typed email role and presentation helpers" do
    user = User.new(name: "Owner", email: "owner@example.test", role: "admin", password: USER_PASSWORD, password_confirmation: USER_PASSWORD)

    assert user.valid?
    assert_equal "Admin", user.role_label
    assert_equal "O", user.initials
  end

  # `User.role` is a Haxe `Role` enum abstract with `@:railsEnum`. These tests
  # pin the Rails side of that contract: a normal Rails enum over a string
  # column, with the names taken from the Haxe type.
  test "role is a Rails enum whose names come from the Haxe Role type" do
    assert_equal({ "member" => "member", "admin" => "admin", "maintainer" => "maintainer", "guest" => "guest" }, User.roles)

    admin = create_user!(name: "Enum Admin", email: "enum-admin@example.test", role: "admin")
    member = create_user!(name: "Enum Member", email: "enum-member@example.test")

    assert_equal "admin", admin.role
    assert admin.admin?
    assert admin.can_manage_users
    assert_equal "member", member.role
    assert_not member.can_manage_users
    assert_equal [admin], User.admin.to_a
    assert_equal [admin], User.where(role: "admin").to_a
    assert_equal "admin", User.connection.select_value("SELECT role FROM users WHERE id = #{admin.id}")
  end

  test "role label covers every role" do
    labels = User.roles.keys.map { |role| User.new(role: role).role_label }

    assert_equal %w[Member Admin Maintainer Guest], labels
  end

  test "an unknown role is a validation error, not an exception" do
    user = User.new(name: "Owner", email: "owner-role@example.test", role: "owner", password: USER_PASSWORD, password_confirmation: USER_PASSWORD)

    assert_not user.valid?
    assert_includes user.errors[:role], "is not included in the list"
  end

  test "owns chat messages through typed association metadata" do
    user = create_user!(name: "Owner", email: "owner-chat@example.test", role: "admin")
    message = ChatMessage.create!(body: "typed room note", user: user)

    assert_equal [message], user.chat_messages.to_a
  end
end

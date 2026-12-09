require "test_helper"

class TodosControllerTest < ActionDispatch::IntegrationTest
  test "signed-out users see the designed DeviseHx login page" do
    get "/todos"

    assert_redirected_to "/users/sign_in"

    get "/users/sign_in"

    assert_response :success
    assert_includes @response.body, "login-shell"
    assert_includes @response.body, "Sign in to the typed Rails board."
    assert_includes @response.body, "owner@example.test"
    assert_includes @response.body, "password123"
    assert_includes @response.body, "Continue as guest"
    assert_includes @response.body, "Devise owns Warden"
  end

  test "failed devise login shows the typed HHX flash message" do
    create_user!(name: "owner", email: "owner-flash@example.test", role: "admin")

    post "/users/sign_in", params: { user: { email: "owner-flash@example.test", password: "wrong-password" } }

    assert_response :unprocessable_entity
    assert_includes @response.body, "login-flash"
    assert_includes @response.body, "Session message"
    assert_match(/Invalid/i, @response.body)
  end

  test "index renders the authenticated RailsHx todo page scoped to current user" do
    user = create_user!(name: "owner", email: "owner@example.test", role: "admin")
    other_user = create_user!(name: "member", email: "member@example.test", role: "member")
    Todo.create!(title: "zed open task", is_completed: false, user: user)
    Todo.create!(title: "alpha open task", is_completed: false, user: user)
    Todo.create!(title: "completed hidden task", is_completed: true, user: user)
    Todo.create!(title: "other user private task", is_completed: false, user: other_user)
    ChatMessage.create!(body: "typed chat note", user: user)
    ChatMessage.create!(body: "note from another author", user: other_user)

    sign_in user
    get "/todos"

    assert_response :success
    assert_includes @response.body, "Typed Rails, polished Ruby."
    assert_includes @response.body, "RailsHx sample"
    assert_includes @response.body, "Devise session active"
    assert_includes @response.body, "owner@example.test"
    assert_includes @response.body, "Log out"
    assert_includes @response.body, "Users"
    assert_includes @response.body, "Typed Turbo room"
    assert_includes @response.body, "typed chat note"
    # Each chat row reads its author through `message.user.name`.
    assert_select ".chat-message", text: /owner\s+typed chat note/
    assert_select ".chat-message", text: /member\s+note from another author/
    assert_includes @response.body, "alpha open task"
    assert_includes @response.body, "zed open task"
    assert_not_includes @response.body, "completed hidden task"
    assert_not_includes @response.body, "other user private task"
    assert_not_includes @response.body, "DeviseHx auth layer"
    assert_not_includes @response.body, "Continue as guest"
    assert_operator @response.body.index("alpha open task"), :<, @response.body.index("zed open task")
    assert_includes @response.body, "typed columns"
  end

  test "create permits haxe-authored params and server-owns user assignment" do
    user = create_user!(name: "owner", email: "owner-create@example.test", role: "admin")
    other_user = create_user!(name: "attacker", email: "attacker-create@example.test", role: "member")
    sign_in user

    assert_difference "Todo.count", 1 do
      post "/todos", params: { todo: { title: "from params", notes: "typed notes", is_completed: true, user_id: other_user.id, ignored: "nope" } }
    end

    assert_redirected_to "/todos"
    todo = Todo.order(:id).last
    assert_equal "from params", todo.title
    assert_equal "typed notes", todo.notes
    assert_not todo.is_completed
    assert_equal user, todo.user
  end

  test "create re-renders the form with 422 and the validation error for an invalid record" do
    user = create_user!(name: "owner", email: "owner-invalid@example.test", role: "admin")
    sign_in user

    assert_no_difference "Todo.count" do
      post "/todos", params: { todo: { title: "   ", notes: "missing title", user_id: user.id } }
    end

    assert_response :unprocessable_entity
    assert_includes @response.body, "todo-form"
    assert_select "p.field-error", text: "can't be blank"
    # The form is bound to the rejected record, so it keeps the submitted notes.
    assert_select "textarea[name='todo[notes]']", text: /missing title/
  end

  test "create answers a Turbo form submit for an invalid record with the 422 page" do
    user = create_user!(name: "owner", email: "owner-invalid-turbo@example.test", role: "admin")
    sign_in user

    assert_no_difference "Todo.count" do
      post "/todos",
        params: { todo: { title: "", notes: "x" * 501 } },
        headers: { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }
    end

    assert_response :unprocessable_entity
    assert_equal "text/html", @response.media_type
    assert_select "p.field-error", text: "can't be blank"
    assert_select "p.field-error", text: /is too long/
  end

  test "users update re-renders the rejected user with its errors and submitted values" do
    user = create_user!(name: "owner", email: "owner-update-errors@example.test", role: "admin")
    managed = create_user!(name: "member", email: "member-update-errors@example.test", role: "member")
    sign_in user

    patch "/users/#{managed.id}", params: { user: { name: "Renamed Member", email: "owner-update-errors@example.test", role: "member" } }

    assert_response :unprocessable_entity
    assert_includes @response.body, "Could not update user"
    assert_select ".user-card-form .error-summary", text: /Email has already been taken/
    assert_select "#user_#{managed.id}_name[value='Renamed Member']"
    assert_equal "member", managed.reload.name
  end

  test "completed route renders signed-in user's completed todo titles" do
    user = create_user!(name: "owner", email: "owner-completed@example.test", role: "member")
    other_user = create_user!(name: "other", email: "other-completed@example.test", role: "member")
    Todo.create!(title: "beta done", is_completed: true, user: user)
    Todo.create!(title: "alpha done", is_completed: true, user: user)
    Todo.create!(title: "still open", is_completed: false, user: user)
    Todo.create!(title: "other done", is_completed: true, user: other_user)
    sign_in user

    get "/todos/completed"

    assert_response :success
    assert_equal "Completed todos: alpha done, beta done", @response.body
  end

  test "complete route marks only the signed-in user's todo complete" do
    user = create_user!(name: "owner", email: "owner-complete@example.test", role: "member")
    other_user = create_user!(name: "other", email: "other-complete@example.test", role: "member")
    todo = Todo.create!(title: "mark me", is_completed: false, user: user)
    other_todo = Todo.create!(title: "not yours", is_completed: false, user: other_user)
    sign_in user

    patch "/todos/#{todo.id}/complete"

    assert_redirected_to "/todos"
    assert Todo.find(todo.id).is_completed

    patch "/todos/#{other_todo.id}/complete"

    assert_response :not_found
    assert_equal "Todo not found", @response.body
    assert_not Todo.find(other_todo.id).is_completed
  end

  test "optional and glob route actions expose typed route params" do
    user = create_user!(name: "owner", email: "owner-route-params@example.test", role: "member")
    Todo.create!(title: "route counted", is_completed: false, user: user)
    sign_in user

    get "/reports/2026"

    assert_response :success
    assert_equal "Todo report for 2026: 1 todos", @response.body

    get "/reports"

    assert_response :success
    assert_equal "Todo report for all years: 1 todos", @response.body

    get "/files/docs/readme"

    assert_response :success
    assert_equal "text/plain", @response.media_type
    assert_equal "RailsHx file route: docs/readme\n", @response.body
  end

  test "guest sign in prepares the guest user and reaches protected RailsHx pages" do
    assert_difference "User.where(email: 'guest@example.test').count", 1 do
      post "/guest"
    end

    assert_redirected_to "/todos"
    get "/todos"
    assert_response :success
    assert_includes @response.body, "Guest Workspace"
    assert_includes @response.body, "Devise session active"
    assert_not_includes @response.body, "Users"

    get "/users"
    assert_redirected_to "/todos"
  end

  test "devise sign out returns users to protected login flow" do
    user = create_user!(name: "session owner", email: "session-clear@example.test", role: "maintainer")
    sign_in user

    delete "/users/sign_out"

    assert_redirected_to "/"
    get "/todos"
    assert_redirected_to "/users/sign_in"
  end

  test "users page renders admin-only typed CRUD" do
    user = create_user!(name: "owner", email: "owner-users@example.test", role: "admin")
    managed = create_user!(name: "member", email: "member-users@example.test", role: "member")
    sign_in user

    get "/users"

    assert_response :success
    assert_includes @response.body, "Admin-only RailsHx user management"
    assert_includes @response.body, "Typed users, ordinary Rails CRUD."
    assert_includes @response.body, "owner-users@example.test"
    assert_includes @response.body, "member-users@example.test"
    assert_includes @response.body, "Create user"
    assert_includes @response.body, "Save user"
    assert_includes @response.body, "Remove user"
    assert_includes @response.body, "Back to todo board"

    assert_difference "User.count", 1 do
      post "/users", params: { user: { name: "New Admin", email: "new-admin@example.test", role: "admin", password: USER_PASSWORD, password_confirmation: USER_PASSWORD } }
    end
    assert_redirected_to "/users"
    follow_redirect!
    assert_response :success
    assert_includes @response.body, "app-flash"
    assert_includes @response.body, "User saved"
    assert_equal "admin", User.find_by(email: "new-admin@example.test").role

    patch "/users/#{managed.id}", params: { user: { name: "Updated Member", email: "updated-member@example.test", role: "maintainer" } }
    assert_redirected_to "/users"
    follow_redirect!
    assert_includes @response.body, "User updated"
    managed.reload
    assert_equal "Updated Member", managed.name
    assert_equal "maintainer", managed.role

    assert_difference "User.count", -1 do
      delete "/users/#{managed.id}"
    end
    assert_redirected_to "/users"
    follow_redirect!
    assert_includes @response.body, "User removed"
  end

  test "users create re-renders validation feedback for duplicate emails and password mismatches" do
    user = create_user!(name: "owner", email: "owner-user-errors@example.test", role: "admin")
    create_user!(name: "member", email: "member-user-errors@example.test", role: "member")
    sign_in user

    assert_no_difference "User.count" do
      post "/users", params: {
        user: {
          name: "Dupe",
          email: "member-user-errors@example.test",
          role: "member",
          password: USER_PASSWORD,
          password_confirmation: "different-password"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_includes @response.body, "app-flash"
    assert_includes @response.body, "Could not save user"
    assert_includes @response.body, "Review user details"
    assert_match(/Email has already been taken|Password confirmation doesn&#39;t match|Password confirmation doesn&#x27;t match/, @response.body)
    assert_includes @response.body, "member-user-errors@example.test"
  end

  test "users create rejects a role outside the Role enum" do
    user = create_user!(name: "owner", email: "owner-role-errors@example.test", role: "admin")
    sign_in user

    assert_no_difference "User.count" do
      post "/users", params: { user: { name: "Owner Role", email: "owner-role-new@example.test", role: "owner", password: USER_PASSWORD, password_confirmation: USER_PASSWORD } }
    end

    assert_response :unprocessable_entity
    assert_includes @response.body, "Could not save user"
    assert_includes @response.body, "Role is not included in the list"
  end

  test "non-admin users cannot manage users" do
    user = create_user!(name: "member", email: "member-denied@example.test", role: "member")
    managed = create_user!(name: "managed", email: "managed-denied@example.test", role: "member")
    sign_in user

    get "/users"

    assert_redirected_to "/todos"

    # `before_action :require_admin` halts every action, not only `index`.
    assert_no_difference "User.count" do
      post "/users", params: { user: { name: "Sneaky", email: "sneaky@example.test", role: "admin", password: USER_PASSWORD, password_confirmation: USER_PASSWORD } }
      delete "/users/#{managed.id}"
    end
    assert_redirected_to "/todos"

    patch "/users/#{managed.id}", params: { user: { name: "Renamed", email: "managed-denied@example.test", role: "admin" } }

    assert_redirected_to "/todos"
    assert_equal "member", managed.reload.role
  end

  test "chat message create permits haxe-authored params and server-owns user assignment" do
    user = create_user!(name: "room owner", email: "room-create@example.test", role: "maintainer")
    other_user = create_user!(name: "room spoof", email: "room-spoof@example.test", role: "member")
    sign_in user

    assert_difference "ChatMessage.count", 1 do
      post "/chat_messages", params: { chat_message: { body: "from typed room", user_id: other_user.id, ignored: "nope" } }
    end

    assert_redirected_to "/todos"
    message = ChatMessage.order(:id).last
    assert_equal "from typed room", message.body
    assert_equal user, message.user
  end

  test "chat message create broadcasts through Turbo Streams for turbo clients" do
    user = create_user!(name: "room stream owner", email: "room-stream@example.test", role: "maintainer")
    sign_in user

    assert_difference "ChatMessage.count", 1 do
      post "/chat_messages",
        params: { chat_message: { body: "streamed row", user_id: user.id } },
        headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    assert_response :no_content
  end
end

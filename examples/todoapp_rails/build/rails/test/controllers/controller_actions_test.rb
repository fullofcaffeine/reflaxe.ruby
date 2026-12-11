require "test_helper"

# Rails runs only public instance methods of a controller as actions. RailsHx
# emits a private Haxe method, such as the `requireAdmin` guard and the
# `renderIndex` helper of src/controllers/UsersController.hx, as a private Ruby
# method. So a route cannot run a helper as an action, which would skip the
# filters that an `only:` option scopes to the real actions.
class ControllerActionsTest < ActionDispatch::IntegrationTest
  test "only the public Haxe methods are controller actions" do
    assert_equal %w[create destroy index update], UsersController.action_methods.to_a.sort
    assert_equal %w[complete completed create file index optional_report], TodosController.action_methods.to_a.sort
    assert_includes UsersController.private_instance_methods(false), :require_admin
    assert_includes TodosController.private_instance_methods(false), :render_board
  end

  test "a Rails-owned route to a private helper finds no action" do
    # Load the controller before with_routing: a controller class keeps the URL
    # helpers of the route set that is active when Rails first loads it.
    assert_not_includes UsersController.action_methods, "require_admin"

    with_routing do |routes|
      # A dynamic :action segment is deprecated in Rails 8.1 but still
      # dispatched, so an app route file may still contain one.
      ActionDispatch.deprecator.silence do
        routes.draw do
          get "/probe/require_admin", to: "users#require_admin"
          get "/probe/:action", controller: "users"
        end
      end

      get "/probe/require_admin"
      assert_response :not_found

      get "/probe/render_index"
      assert_response :not_found
    end
  end
end

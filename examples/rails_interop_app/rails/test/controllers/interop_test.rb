require "test_helper"

# Request tests of the mixed app. Each page crosses the Haxe/Rails boundary in
# both directions; `npm run test:rails-interop` runs them with REQUIRE_RAILS=1.
class InteropTest < ActionDispatch::IntegrationTest
  test "haxe shell renders legacy ruby and erb boundaries" do
    get "/haxe-shell"

    assert_response :success
    assert_includes @response.body, "Haxe shell, legacy Rails parts."
    assert_includes @response.body, "POC priced by legacy Ruby at $12.99"
    assert_includes @response.body, "Legacy ERB partial"
    # `BadgeTone.Warm` in Haxe reaches the Rails-owned partial as "warm".
    assert_includes @response.body, "legacy-badge--warm"
    assert_includes @response.body, "HHX island rendered from Haxe"
    assert_select "a.cta-link[href=?]", legacy_shell_path
  end

  test "legacy erb shell consumes generated haxe service and partial" do
    get "/legacy-shell"

    assert_response :success
    assert_includes @response.body, "Legacy ERB, typed Haxe inside."
    assert_includes @response.body, "HHX island rendered from ERB"
    assert_includes @response.body, "Ruby called a generated Haxe service with no adapter."
    assert_includes @response.body, "Typed Haxe summarized 2 Rails surfaces."
  end
end

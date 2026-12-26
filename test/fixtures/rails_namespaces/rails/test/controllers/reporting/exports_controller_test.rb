require "test_helper"

class Reporting::ExportsControllerTest < ActionDispatch::IntegrationTest
  # The Haxe classes are in the package `exports`, and `@:native` names them.
  test "a route reaches a controller that @:native puts in a namespace" do
    assert_enqueued_with(job: Reporting::ExportJob, args: ["invoices"]) do
      post "/exports"
    end
    assert_response :success
    assert_equal "queued", response.body
  end

  test "a job runs the method of its Haxe parent" do
    assert_equal Reporting::ApplicationJob, Reporting::ExportJob.superclass
    assert_equal "exported invoices", Reporting::ExportJob.perform_now("invoices")
  end
end

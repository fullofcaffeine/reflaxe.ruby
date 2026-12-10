require "test_helper"

# `Admin` is defined only by the app/controllers/admin directory. Rails
# generators write namespaced tests in this compact form too, so loading this
# file also needs Zeitwerk to define `Admin`.
class Admin::ReportsControllerTest < ActionDispatch::IntegrationTest
  test "the namespaced controller answers through its namespaced route" do
    Billing::Invoice.create!(number: "B-2", settled: true)
    Billing::Invoice.create!(number: "A-1", settled: true)
    Billing::Invoice.create!(number: "C-3", settled: false)

    get admin_reports_path

    assert_equal "/admin/reports", admin_reports_path
    assert_response :success
    assert_equal "Settled: A-1, B-2", response.body
    assert_equal "Admin::ReportsController", @controller.class.name
  end
end

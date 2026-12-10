require "test_helper"

class Billing::InvoicesControllerTest < ActionDispatch::IntegrationTest
  test "index renders its view from app/views/billing/invoices" do
    Billing::Invoice.create!(number: "B-2")
    Billing::Invoice.create!(number: "A-1")

    get billing_invoices_path

    assert_response :success
    assert_select "ul.invoices li.invoice", count: 2
    assert_equal %w[A-1 B-2], css_select("li.invoice").map(&:text)
  end

  test "settle enqueues the namespaced job by its constant name" do
    invoice = Billing::Invoice.create!(number: "A-1")

    assert_enqueued_with(job: Billing::SettleInvoiceJob, args: [invoice.id], queue: "billing") do
      patch settle_billing_invoice_path(invoice)
    end
    assert_redirected_to billing_invoices_path
    assert_equal 303, response.status

    perform_enqueued_jobs
    assert invoice.reload.settled
  end
end

require "test_helper"

class Billing::SettleInvoiceJobTest < ActiveJob::TestCase
  test "perform settles the invoice" do
    invoice = Billing::Invoice.create!(number: "A-1")

    Billing::SettleInvoiceJob.perform_now(invoice.id)

    assert invoice.reload.settled
  end

  test "a missing invoice is discarded, not retried" do
    assert_nothing_raised { Billing::SettleInvoiceJob.perform_now(0) }
    assert_no_enqueued_jobs
  end

  test "the job keeps its queue and its namespaced name" do
    assert_equal "billing", Billing::SettleInvoiceJob.queue_name
    assert_equal "Billing::SettleInvoiceJob", Billing::SettleInvoiceJob.new(1).serialize["job_class"]
  end
end

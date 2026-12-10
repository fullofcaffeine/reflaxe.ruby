require "test_helper"

# There is no app/models/billing.rb: `Billing` is an implicit namespace.
class Billing::InvoiceTest < ActiveSupport::TestCase
  test "the namespaced model maps to its table" do
    assert_equal "billing_invoices", Billing::Invoice.table_name
    assert_equal "Billing::Invoice", Billing::Invoice.model_name.name
    assert_kind_of Module, Billing
    assert_not_kind_of Class, Billing
  end

  test "the namespaced model validates and persists" do
    invoice = Billing::Invoice.new(number: "")

    assert_not invoice.save
    assert_includes invoice.errors[:number], "can't be blank"

    invoice.number = "A-1"
    assert invoice.save
    assert_equal false, invoice.reload.settled
  end
end

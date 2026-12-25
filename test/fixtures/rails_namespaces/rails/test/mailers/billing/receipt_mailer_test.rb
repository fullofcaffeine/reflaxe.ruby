require "test_helper"

class Billing::ReceiptMailerTest < ActionMailer::TestCase
  # The mailer names no template. Rails finds both parts by the namespace.
  test "rails finds the views of a namespaced mailer" do
    mail = Billing::ReceiptMailer.with(email: "customer@example.test").paid

    assert_includes mail.html_part.body.to_s, "<p>Your invoice is paid.</p>"
    assert_includes mail.text_part.body.to_s, "Your invoice is paid."
  end

  # Rails gives a preview the name of its mailer: /rails/mailers/billing/receipt_mailer.
  test "a preview has the namespace of its mailer" do
    ActionMailer::Preview.all

    preview = ActionMailer::Preview.find("billing/receipt_mailer")
    assert_equal Billing::ReceiptMailerPreview, preview
    assert_equal ["customer@example.test"], preview.call("paid").to
    assert_equal ["sample@example.test"], ActionMailer::Preview.find("sample").call("receipt").to
  end
end

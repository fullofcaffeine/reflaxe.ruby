require "test_helper"

class Billing::InvoicesControllerTest < ActionDispatch::IntegrationTest
  test "index renders its view from app/views/billing/invoices" do
    Billing::Invoice.create!(number: "B-2")
    Billing::Invoice.create!(number: "A-1")

    get billing_invoices_path

    assert_response :success
    assert_select "ul.invoices li.invoice", count: 3
    assert_equal %w[A-1 B-2 C-3], css_select("li.invoice").map(&:text)
    assert_select "a.new-invoice[href=?]", new_billing_invoice_path
  end

  # The Haxe method `newAction` is the Rails `new` action through
  # `@:native("new")`. The compiler once took it for the constructor and did
  # not emit `def new`, so this request failed with ActionNotFound.
  test "the new action renders its view from app/views/billing/invoices" do
    get new_billing_invoice_path

    assert_response :success
    assert_equal "new", @controller.action_name
    assert_select "section.invoice-form-page form[action=?]", billing_invoices_path
  end

  # `paramId` is private in Haxe, so the compiler emits it as a private Ruby
  # method, and Rails' action list leaves it out. The `@:native("new")` method
  # is public and stays the `new` action.
  test "the private Haxe helper is not an action" do
    assert_equal %w[create index new replace_number settle], Billing::InvoicesController.action_methods.to_a.sort
    assert_includes Billing::InvoicesController.private_instance_methods(false), :param_id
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

  # The compiler gives `models.billing.Invoice` the keys that ActiveModel::Name
  # derives from `Billing::Invoice`, and AppRoutes defines the routes that
  # Rails' polymorphic routes look up from them. The table `billing_invoices`
  # carries the namespace too, and the route names must not repeat it.
  test "Rails derives the namespaced keys that the app uses" do
    model_name = Billing::Invoice.model_name
    invoice = Billing::Invoice.create!(number: "A-1")
    # Rails 8 loads the route set lazily in tests: a route helper loads it, but
    # named_routes.names does not. Call a helper first, so the result does not
    # depend on whether an earlier test already made a request.
    assert_equal "/billing/invoices", billing_invoices_path
    route_names = Rails.application.routes.named_routes.names.map(&:to_s)

    assert_includes route_names, "billing_invoices"
    assert_empty route_names.grep(/billing_billing/)

    assert_equal "billing_invoice", model_name.param_key
    assert_equal "billing_invoices", model_name.route_key
    assert_equal "billing_invoice", model_name.singular_route_key
    assert_equal billing_invoices_path, polymorphic_path(Billing::Invoice.new)
    assert_equal settle_billing_invoice_path(invoice), polymorphic_path([:settle, invoice])
  end

  test "the RailsHx form posts what Rails' own form_with model: posts" do
    rails_form = form_fields(ApplicationController.render(inline: "<%= form_with(model: Billing::Invoice.new) { |form| form.text_field(:number) } %>"))

    get new_billing_invoice_path
    railshx_form = form_fields(response.body)

    assert_equal ["/billing/invoices", ["billing_invoice[number]"]], railshx_form
    assert_equal rails_form, railshx_form
  end

  test "create reads the params that the RailsHx form posts" do
    get new_billing_invoice_path
    action, names = form_fields(response.body)

    assert_difference -> { Billing::Invoice.count }, 1 do
      post action, params: names.to_h { |name| [name, "F-1"] }
    end
    assert_redirected_to billing_invoices_path
    assert_equal %w[C-3 F-1], Billing::Invoice.order(:number).pluck(:number)
  end

  # The request that `rails generate scaffold billing/invoice` writes.
  test "create reads the params of a Rails scaffold request" do
    assert_difference -> { Billing::Invoice.count }, 1 do
      post billing_invoices_url, params: { billing_invoice: { number: "S-1" } }
    end
    assert_response :see_other
  end

  private

  # The action and the text field names of the first form in `html`.
  def form_fields(html)
    form = Nokogiri::HTML::DocumentFragment.parse(html).at_css("form")
    [form["action"], form.css("input[type=text]").map { |input| input["name"] }]
  end
end

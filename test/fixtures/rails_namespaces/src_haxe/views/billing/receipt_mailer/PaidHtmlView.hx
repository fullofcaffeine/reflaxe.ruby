package views.billing.receipt_mailer;

import rails.action_view.HtmlNode;

@:railsTemplate("billing/receipt_mailer/paid.html.erb")
class PaidHtmlView {
	public static function render():HtmlNode {
		return <p>Your invoice is paid.</p>;
	}
}

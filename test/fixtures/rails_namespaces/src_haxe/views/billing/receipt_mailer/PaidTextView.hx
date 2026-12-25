package views.billing.receipt_mailer;

import rails.action_view.HtmlNode;

@:railsTemplate("billing/receipt_mailer/paid.text.erb")
class PaidTextView {
	public static function render():HtmlNode {
		return <>Your invoice is paid.</>;
	}
}

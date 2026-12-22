package views;

import rails.action_view.HtmlNode;

typedef TallyReceiptLocals = {
	var productName:String;
}

// The template of `mailers.TallyMailer.receipt` (haxe_ruby-fj0j.43 fixture).
// Ruby output: `app/views/mailers/tally_mailer/receipt.html.erb`.

@:railsTemplate("mailers/tally_mailer/receipt.html.erb")
@:railsTemplateAst("render")
class TallyReceiptView {
	public static function render(locals:TallyReceiptLocals):HtmlNode {
		return <p>Your ${locals.productName} receipt.</p>;
	}
}

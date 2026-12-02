package views;

import rails.action_view.HtmlNode;

typedef InventoryLocals = {
	var quantities:Array<Int>;
}

// A typed HHX partial whose only std reference sits in generated ERB.
//
// `Lambda.exists` has no native lowering, so the ERB code tag calls the
// compiled `Lambda` class. The heading text spells "Type", which is page copy
// and must not pull the Haxe `Type` class into the output.

@:railsTemplate("inventory/_summary")
@:railsTemplateAst("render")
class InventoryView {
	public static function render(locals:InventoryLocals):HtmlNode {
		return <section id="inventory">
			<h2>Type of stock</h2>
			<if ${Lambda.exists(locals.quantities, quantity -> quantity > 10)}>
				<p class="bulk">Bulk stock</p>
			</if>
		</section>;
	}
}

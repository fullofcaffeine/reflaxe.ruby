package views;

import rails.action_view.HtmlAttr;
import rails.action_view.HtmlNode;

typedef RawTextLocals = {
	var open:Bool;
	var note:String;
}

/** Markup, as an author writes it. **/
@:railsTemplate("raw/_markup")
@:railsTemplateAst("render")
class MarkupView {
	static function script():HtmlNode {
		return <script id="helper">var f = "<% boom %>";</script>;
	}

	public static function render(locals:RawTextLocals):HtmlNode {
		return <section>
			<script id="tag">var t = "<%= boom %>";</script>
			<script id="less">if (1 < 2 && 1 <= 2) t = 1 << 2 > 3;</script>
			<script id="open">var o = "<%";</script>
			<b id="after-open">${locals.note}</b>
			<style id="style">b::after { content: "<%# boom %>"; } a > b {}</style>
			<SCRIPT id="upper">var u = "<% boom %>";</SCRIPT>
			<script id="nested"><if ${locals.open}><>a < b; "<%"; </><else>c</if><for ${_ in [1, 2]}>"<% boom %>";</for></script>
			${script()}
			<p id="text">1 &lt; 2 &lt;% boom %></p>
		</section>;
	}
}

/** Hand-built nodes. Two neighbours must not make a tag together. **/
@:railsTemplate("raw/_nodes")
@:railsTemplateAst("render")
class NodesView {
	public static function render(locals:RawTextLocals):HtmlNode {
		return HtmlNode.Fragment([
			HtmlNode.Element("script", [HtmlAttr.Static("id", "TAG")], [HtmlNode.Text(Texts.TAG)]),
			HtmlNode.Element("SCRIPT", [HtmlAttr.Static("id", "TWO_TAGS")], [HtmlNode.Text(Texts.TWO_TAGS)]),
			HtmlNode.Element("style", [HtmlAttr.Static("id", "OPEN")], [HtmlNode.Text(Texts.OPEN)]),
			HtmlNode.Element("b", [HtmlAttr.Static("id", "note")], [HtmlNode.ExprText(locals.note)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "OPEN_TWICE")], [HtmlNode.Text(Texts.OPEN_TWICE)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "CLOSE")], [HtmlNode.Text(Texts.CLOSE)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "LITERAL")], [HtmlNode.Text(Texts.LITERAL)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "SHORT")], [HtmlNode.Text(Texts.SHORT)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "MIXED")], [HtmlNode.Text(Texts.MIXED)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "ENTITY")], [HtmlNode.Text(Texts.ENTITY)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "QUOTES")], [HtmlNode.Text(Texts.QUOTES)]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "LESS PERCENT")], [HtmlNode.Text(Texts.LESS), HtmlNode.Fragment([HtmlNode.Text(Texts.PERCENT)])]),
			HtmlNode.Element("script", [HtmlAttr.Static("id", "OPEN CLOSE")],
				[
					HtmlNode.Text(Texts.OPEN),
					HtmlNode.If(locals.open, HtmlNode.Text(Texts.CLOSE), null)
				]),
			HtmlNode.Element("xmp", [HtmlAttr.Static("id", "TAG OPEN")], [HtmlNode.Text(Texts.TAG), HtmlNode.Text(Texts.OPEN)]),
			HtmlNode.Element("textarea", [HtmlAttr.Static("id", "TAG")], [HtmlNode.Text(Texts.TAG)]),
			HtmlNode.Element("title", [HtmlAttr.Static("id", "OPEN")], [HtmlNode.Text(Texts.OPEN)]),
			HtmlNode.Element("p", [HtmlAttr.Static("id", "LESS PERCENT")], [HtmlNode.Text(Texts.LESS), HtmlNode.Text(Texts.PERCENT)])
		]);
	}
}

package views;

import haxe.ds.Option;
import rails.action_view.HtmlNode;
import shop.Color;
import shop.Site;

@:railsTemplate("inline/_functions")
@:railsTemplateAst("render")
class FunctionsView {
	static function bracketed(value:String):String {
		return "[" + value + "]";
	}

	static function siteOf(value:String):String {
		return Site.twice(value);
	}

	public static function render(locals:SiteLocals):HtmlNode {
		return <section title=${Site.twice(locals.website)}>
			<i id="once">${Site.once(locals.website)}</i>
			<i id="twice">${Site.twice(locals.website)}</i>
			<i id="nested">${Site.nested(locals.website)}</i>
			<i id="early">${Site.early(locals.website)}</i>
			<i id="changed">${Site.changed(locals.website)}</i>
			<i id="changed-after">${locals.website}</i>
			<i id="product">${Site.product(locals.count, locals.count + 1)}</i>
			<i id="shadow">${Site.shadow("q", locals.website)}</i>
			<i id="from-locals">${Site.fromLocals(locals)}</i>
			<i id="host">${new Site(locals.website).host()}</i>
			<i id="cast">${((locals.website : Site) : String)}</i>
			<i id="deep">${Site.twice(locals.item.sub.name)}</i>
			<i id="helper-argument">${bracketed(Site.twice(locals.website))}</i>
			<i id="in-helper">${siteOf(Site.early(locals.website))}</i>
			<i id="concat">${"a" + Site.early(locals.website) + "b"}</i>
			<i id="ternary">${locals.open ? Site.early(locals.website) : "x"}</i>
			<i id="lambda">${locals.tags.map(tag -> Site.twice(tag + locals.website)).join(" ")}</i>
			<if ${Site.twice(locals.website) == "a.b,a.b"}><i id="condition">yes</i></if>
			<for ${tag in locals.tags}><b>${Site.early(tag)}${Site.twice(locals.website)}</b></for>
		</section>;
	}
}

@:railsTemplate("inline/_enums")
@:railsTemplateAst("render")
class EnumsView {
	static final WARM = Rgb(9, 9, 9);

	static function text(color:Color):String {
		return Std.string(color);
	}

	static function isRed(color:Color):Bool {
		return color == Red;
	}

	public static function render(locals:SiteLocals):HtmlNode {
		return <section title=${Color.Rgb(1, 2, 3)}>
			<i id="arguments">${Color.Rgb(1, 2, 3)}</i>
			<i id="local-argument">${Rgb(locals.count, 2, 3)}</i>
			<i id="plain">${Color.Red}</i>
			<i id="optional">${Named(locals.website)}</i>
			<i id="nested">${Named("<b>", Rgb(1, 2, 3))}</i>
			<i id="reserved">${Class(1)}</i>
			<i id="helper">${text(Rgb(1, 2, 3))}</i>
			<i id="helper-plain">${isRed(Red)}</i>
			<i id="equal">${locals.color == Red}</i>
			<i id="not-equal">${locals.color != Red}</i>
			<i id="enum-equal">${Type.enumEq(Rgb(1, 2, 3), Rgb(locals.count, 2, 3))}</i>
			<i id="ternary">${locals.open ? Rgb(1, 2, 3) : Red}</i>
			<i id="nested-ternary">${locals.open ? (locals.open ? Rgb(1, 2, 3) : Red) : Red}</i>
			<i id="concat">${"c " + Rgb(1, 2, 3)}</i>
			<i id="string">${Std.string(Rgb(1, 2, 3))}</i>
			<i id="static">${WARM}</i>
			<i id="switch">${switch (Rgb(locals.count, 2, 3)) { case Red: "red"; case Rgb(r, _, _): "r" + r; case _: "other"; }}</i>
			<i id="join">${[Red, Rgb(1, 2, 3)].join(";")}</i>
			<i id="map">${[1, 2].map(Class).join(";")}</i>
			<i id="function">${[Class][0](4)}</i>
			<i id="option">${Some(3)}</i>
			<if ${locals.color == Red}><i id="condition">yes</i></if>
		</section>;
	}
}

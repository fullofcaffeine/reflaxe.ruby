package views;

import rails.action_view.HtmlNode;
import rails.action_view.Template;

/** Operators whose 1.x value or text could be wrong. **/
@:railsTemplate("arithmetic/_values")
@:railsTemplateAst("render")
class ValuesView {
	static function half(value:Float):Float {
		return value / 2;
	}

	public static function render(locals:ReportLocals):HtmlNode {
		return <section title=${locals.done / 2} data-share=${"share " + locals.done / locals.total}>
			<i id="quotient">${locals.done / 2}</i>
			<i id="quotient-local">${locals.done / locals.total}</i>
			<i id="percent">${locals.done * 100 / locals.total}</i>
			<i id="chain">${locals.done / 2 + 1}</i>
			<i id="negative">${-(locals.done / 2)}</i>
			<i id="either">${locals.admin ? locals.done / 2 : 0}</i>
			<i id="text">${Std.string(locals.done / 2)}</i>
			<i id="concat">${"half: " + locals.done / 2 + "h"}</i>
			<i id="helper">${half(locals.done)}</i>
			<i id="rounded">${Math.round(locals.rate * 10) / 10}</i>
			<i id="largest">${Math.max(locals.done, locals.total) / 2}</i>
			<i id="truncated">${Std.int(locals.done / 2)}</i>
			<i id="ceiling">${Math.ceil(locals.done / 2)}</i>
			<i id="dynamic">${locals.any / 2}</i>
			<i id="dynamic-sum">${locals.any + 1}</i>
			<i id="compare">${locals.done / 2 > 3}</i>
			<i id="left">${locals.done << 29}</i>
			<i id="left-count">${1 << locals.done}</i>
			<i id="right">${locals.done >> 1}</i>
			<i id="right-count">${locals.total >> locals.done}</i>
			<i id="unsigned">${locals.done >>> 28}</i>
			<i id="fixed">${locals.fixed + 1}</i>
			<i id="fixed-product">${locals.fixed * locals.fixed}</i>
			<number_with_delimiter number=${locals.done * 1000 / 2} />
			<number_to_currency number=${locals.done / 2} />
			<number_to_percentage number=${locals.done * 100 / 8} precision=${1} />
			<partial template=${Template.of(ShareView)} locals=${{share: locals.done / 2}} />
		</section>;
	}
}

@:railsTemplate("arithmetic/_share")
@:railsTemplateAst("render")
class ShareView {
	public static function render(locals:{share:Float}):HtmlNode {
		return <em>${locals.share * 2}</em>;
	}
}

/** Expressions that were right in 1.x for every value of their types: this ERB must not change. **/
@:railsTemplate("arithmetic/_plain")
@:railsTemplateAst("render")
class PlainView {
	public static function render(locals:ReportLocals):HtmlNode {
		return <section>
			<p>${locals.price / locals.rate}</p>
			<p>${locals.price / 2}</p>
			<p>${locals.done * 1.5 / locals.total}</p>
			<p>${100.0 * locals.done / 8}</p>
			<p>${Math.floor(locals.done / 2)}</p>
			<p>${locals.done / 2 >= 3}</p>
			<p>${2 > locals.done / 2}</p>
			<p>${locals.done + locals.total * 2 - 1}</p>
			<p>${locals.price * 2 + 1}</p>
			<p>${locals.done & 3 | 4 ^ 1}</p>
			<p>${-locals.done}${~locals.done}</p>
			<p>${locals.fixed >> 2}${locals.fixed & 7}</p>
			<p>${1 << 3}</p>
			<p>${Std.string(locals.price)}</p>
		</section>;
	}
}

/** `%` has the rule of ordinary code: Ruby's floor modulo in `ruby_first`, the Haxe remainder in `portable`. **/
@:railsTemplate("arithmetic/_modulo")
@:railsTemplateAst("render")
class ModuloView {
	public static function render(locals:ReportLocals):HtmlNode {
		return <p>${locals.done % 4}</p>;
	}
}

/** View-local helpers inside the blocks that the ordinary compiler lowers. **/
@:railsTemplate("arithmetic/_helpers")
@:railsTemplateAst("render")
class HelpersView {
	static final MARK = "!";
	static final LIMIT = 3;

	static function label(name:String):String {
		return "<" + name + ">" + MARK;
	}

	static function add(left:Int, right:Int):Int {
		return left + right;
	}

	static function square(value:Int):Int {
		return value * value;
	}

	static function busy(value:Int):Bool {
		return value > LIMIT;
	}

	static function state(open:Bool, name:String):String {
		return open ? (name == "x" ? "x-open" : label(name)) : "closed";
	}

	public static function render(locals:ReportLocals):HtmlNode {
		return <section>
			<i id="nested">${locals.open ? (locals.admin ? label(locals.name) : "member") : "closed"}</i>
			<i id="nested-condition">${locals.open ? (busy(locals.done) ? "busy" : "free") : "closed"}</i>
			<i id="nested-helper">${locals.open ? (locals.admin ? state(locals.admin, locals.name) : "member") : "closed"}</i>
			<if ${locals.open && (locals.admin ? (busy(locals.done) ? true : false) : false)}><i id="guard">busy</i></if>
			<i id="block">${Steps.stepped(add(1, add(2, locals.done)))}</i>
			<i id="once">${Steps.stepped(square(locals.log.push("x")))}</i>
			<i id="log">${locals.log.length}</i>
			<i id="lambda">${locals.tags.map(tag -> label(tag)).join(" ")}</i>
			<i id="function">${locals.tags.map(label).join(" ")}</i>
			<i id="fallback">${(locals.nick ?? label("none")).toUpperCase()}</i>
			<i id="limit">${LIMIT + locals.done}</i>
		</section>;
	}
}

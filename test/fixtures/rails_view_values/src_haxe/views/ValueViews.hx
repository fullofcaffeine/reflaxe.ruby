package views;

import rails.action_view.FlashMessages;
import rails.action_view.HtmlNode;
import shop.Goods;
import views.ValueLocals;

@:railsTemplate("values/_values")
@:railsTemplateAst("render")
class ValuesView {
	public static function render(locals:ValueLocals):HtmlNode {
		return <section title=${Goods.price()} data-date=${"on " + Date.fromString("2026-01-02")}>
			<i id="split">${locals.csv.split(",").length}</i>
			<i id="split-join">${locals.csv.split(",").join("|")}</i>
			<i id="split-empty">${locals.empty.split(",").length}</i>
			<i id="split-spaces">${"a  b".split(" ").length}</i>
			<i id="slice">${locals.tags.slice(1, 2).join("|")}</i>
			<i id="slice-end">${locals.tags.slice(-2, -1).join("|")}</i>
			<i id="slice-outside">${locals.tags.slice(5, 9).length}</i>
			<i id="slice-start">${locals.tags.slice(0, 2).join("|")}</i>
			<i id="concat">${locals.tags.concat(["d"]).length}</i>
			<i id="concat-after">${locals.tags.length}</i>
			<i id="join-floats">${locals.prices.join(" ")}</i>
			<i id="half">${locals.rate * .5 > .25}</i>
			<i id="below">${-.5}</i>
			<i id="is-int">${Std.isOfType(locals.any, Int)}</i>
			<i id="is-float">${Std.isOfType(locals.any, Float)}</i>
			<i id="is-bool">${Std.isOfType(locals.any, Bool)}</i>
			<i id="is-string">${Std.isOfType(locals.anyText, String)}</i>
			<i id="price">${Goods.price()}</i>
			<i id="price-text">${Std.string(Goods.price())}</i>
			<i id="price-concat">${"for " + Goods.price()}</i>
			<i id="tag">${Goods.tag()}</i>
			<i id="color">${Goods.color()}</i>
			<i id="mixed">${Goods.mixed()}</i>
			<i id="stock">${Goods.stock()}</i>
			<i id="date">${Std.string(Date.fromString("2026-01-02 03:04:05"))}</i>
			<i id="untyped-date">${Goods.untypedDate()}</i>
			<i id="untyped-upper">${locals.anyText.toUpperCase()}</i>
			<i id="untyped-index">${locals.anyText.indexOf("l")}</i>
			<i id="untyped-contains">${locals.anyList.contains(2)}</i>
			<i id="untyped-join">${locals.anyList.join("|")}</i>
			<i id="same-list">${locals.tags == locals.tags}</i>
			<i id="equal-list">${locals.tags == ["a", "b", "c"]}</i>
			<i id="other-list">${locals.tags != ["a", "b", "c"]}</i>
			<i id="equal-mixed">${Goods.mixed() == Goods.mixed()}</i>
			<i id="equal-color">${Goods.color() == Goods.color()}</i>
			<i id="equal-text">${locals.anyText == "hello"}</i>
			<i id="same-item">${locals.item == locals.sameItem}</i>
			<i id="copied-item">${locals.item == locals.copiedItem}</i>
			<b id="no-price">${Goods.noPrice()}</b>
			<b id="flash">${locals.open ? (locals.open ? FlashMessages.kind() : "x") : "y"}</b>
		</section>;
	}
}

@:railsTemplate("values/_labels")
@:railsTemplateAst("render")
class LabelsView {
	public static function render(locals:ValueLocals):HtmlNode {
		return <section>
			<link_to url="/a">${locals.count} ${locals.other}</link_to>
			<link_to url="/b">
				${locals.count}
				${locals.other}
			</link_to>
			<link_to url="/c"> ${locals.count} </link_to>
			<link_to url="/d">${locals.count}${locals.other}</link_to>
			<link_to url="/e">${locals.count} of ${locals.other}</link_to>
			<link_to url="/f">${locals.count} <b>${locals.other}</b></link_to>
			<link_to url="/g">${locals.csv}  <!-- a comment --> ${locals.empty}<!-- c --> ${"<b>"}</link_to>
			<button_to url="/h">${locals.count} ${locals.other}</button_to>
			<button_tag>${locals.count} ${locals.other}</button_tag>
			<submit_tag>${locals.count} ${locals.other}</submit_tag>
			<mail_to email="a@b.example">${locals.count} ${locals.other}</mail_to>
			<phone_to phone="1">${locals.count} ${locals.other}</phone_to>
			<sms_to phone="1">${locals.count} ${locals.other}</sms_to>
			<text_area_tag name="note">${locals.count} ${locals.other}</text_area_tag>
			<form_with url="/i" scope="s"><field_label name="n">${locals.count} ${locals.other}</field_label><submit>${locals.count} ${locals.other}</submit></form_with>
		</section>;
	}
}

@:railsTemplate("values/_helpers")
@:railsTemplateAst("render")
class HelpersView {
	static final WORDS = ["x", "<y>"];
	static final LIMITS = {size: 4, unit: {name: "kg"}};
	static final NAMES = ["a" => "A"];
	static final HOUR = 60 * 60;
	static final TITLE = "ab".toUpperCase();
	static final LONG_TITLE = TITLE + "!";

	static function twice(value:String):String {
		return value + "," + value;
	}

	static function outer(value:String):String {
		return twice(value);
	}

	static function popped(from:Array<String>):String {
		return twice(from.pop());
	}

	static function orNone(value:Null<String>):String {
		return value == null ? "none" : value;
	}

	static function unread(value:String):String {
		return "k";
	}

	static function bracketed(value:String):String {
		return "<" + value + ">";
	}

	static function reversed(first:Int, second:String):String {
		return second + first;
	}

	static function same(value:Float):Bool {
		return value == value;
	}

	static function stepped(value:Int):Int {
		return (value += 1) * value;
	}

	static function pair(value:Int, suffix:String):HtmlNode {
		return <b>${value}${suffix},${value}${suffix}</b>;
	}

	static function row(from:Array<String>):HtmlNode {
		return <u>${twice(from.pop())}</u>;
	}

	public static function render(locals:ValueLocals):HtmlNode {
		return <section>
			<i id="twice">${twice(locals.tags.copy().pop())}</i>
			<i id="outer">${outer(locals.tags.copy().pop())}</i>
			<i id="popped">${popped(locals.tags)}</i>
			<i id="popped-after">${locals.tags.length}</i>
			<i id="or-none">${orNone(locals.tags.pop())}</i>
			<i id="or-none-after">${locals.tags.length}</i>
			<i id="unread">${unread(Std.string(locals.tags.push("p"))) + locals.tags.length}</i>
			<i id="bracketed">${bracketed(locals.tags.pop())}</i>
			<i id="reversed">${reversed(locals.tags.length, locals.tags.pop())}</i>
			<i id="random">${same(Math.random())}</i>
			<i id="stepped">${stepped(locals.count)}</i>
			<i id="count-after">${locals.count}</i>
			<i id="nested">${locals.open ? (locals.open ? twice(Std.string(locals.tags.push("n"))) : "") : ""}</i>
			<u id="markup">${pair(locals.tags.push("m"), "!")}</u>
			<u id="markup-after">${locals.tags.length}</u>
			<u id="markup-nested">${row(locals.tags)}</u>
			<i id="words">${WORDS.join("|")}</i>
			<i id="words-nested">${locals.open ? (locals.open ? WORDS.join("|") : "") : ""}</i>
			<i id="size">${LIMITS.size + 1}</i>
			<i id="unit">${LIMITS.unit.name}</i>
			<i id="name">${NAMES.get("a")}</i>
			<i id="hour">${HOUR + 1}</i>
			<i id="title">${LONG_TITLE}</i>
			<i id="shared">${Shared.quoted("q")}</i>
			<i id="shared-nested">${locals.open ? (locals.open ? Shared.quoted("q") : "") : ""}</i>
			<i id="shared-map">${Shared.SIZES.map(Shared.quoted).join("")}</i>
		</section>;
	}
}

/** Each expression here has the warning RHX2037. **/
@:railsTemplate("values/_state")
@:railsTemplateAst("render")
class StateView {
	public static function render(locals:ValueLocals):HtmlNode {
		return <section title=${locals.other++}>
			<i id="after-title">${locals.other}</i>
			<i id="post">${locals.count++}</i>
			<i id="post-after">${locals.count}</i>
			<i id="pre">${--locals.count}</i>
			<i id="add">${locals.count += 5}</i>
			<i id="add-after">${locals.count}</i>
			<i id="text">${locals.csv += "!"}</i>
			<i id="text-after">${locals.csv}</i>
			<i id="nested">${locals.open ? (locals.open ? locals.count++ : 1) : 2}</i>
			<i id="nested-assign">${locals.open ? (locals.open ? (locals.count = 9) : 1) : 2}</i>
			<i id="nested-after">${locals.count}</i>
			<i id="concat">${"n" + locals.count++}</i>
			<if ${locals.count++ == 10}><i id="condition">${locals.count}</i></if>
			<for ${tag in locals.tags}><b>${tag + locals.count++}</b></for>
		</section>;
	}
}

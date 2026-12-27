package views;

import rails.action_view.HtmlNode;
import shop.Counter;

typedef SameLocals = {
	var whole:Float;
	var two:Float;
	var weights:Array<Float>;
	var tags:Array<String>;
	var before:Int;
	var last:Int;
	var low:String;
	var none:Null<String>;
}

/** Expressions that have the value of ordinary code at each level of a view (haxe_ruby-5ef1.64). **/
@:railsTemplate("values/_same")
class SameView {
	static function pair(value:String):String {
		return value + "," + value;
	}

	static function half(value:Float):Float {
		return value / 2;
	}

	static function label(value:Null<String>):String {
		return "<" + value + ">";
	}

	static function row(value:String):HtmlNode {
		return <b>${value}${value}</b>;
	}

	public static function render(locals:SameLocals):HtmlNode {
		return <section>
			<i id="whole">${locals.whole / 2}</i>
			<i id="whole-by-float">${locals.whole / locals.two}</i>
			<i id="int-by-float">${locals.last / locals.two}</i>
			<i id="element">${locals.weights[0] / 2}</i>
			<i id="result">${Counter.weight() / 2}</i>
			<i id="helper">${half(locals.whole)}</i>
			<i id="sum">${(locals.whole + 2) / 2}</i>
			<i id="nested-whole">${locals.last > 0 ? (locals.last > 1 ? locals.whole / 2 : 0.5) : 1.5}</i>
			<i id="before">${locals.tags[-1] == null}</i>
			<i id="before-local">${locals.tags[locals.before] == null}</i>
			<i id="at">${locals.tags[locals.last]}</i>
			<i id="less">${locals.low < "B"}</i>
			<i id="more">${locals.low >= "a"}</i>
			<i id="calls">${pair(Counter.add(locals.tags, "n"))}</i>
			<i id="calls-after">${locals.tags.length}</i>
			<u id="calls-markup">${row(Counter.add(locals.tags, "m"))}</u>
			<i id="calls-markup-after">${locals.tags.length}</i>
			<b id="null">${label(locals.none)}</b>
			<b id="null-nested">${locals.last > 0 ? (locals.last > 1 ? label(locals.none) : "") : ""}</b>
			<b id="null-list">${[locals.none].map(value -> "<" + value + ">").join("")}</b>
		</section>;
	}
}

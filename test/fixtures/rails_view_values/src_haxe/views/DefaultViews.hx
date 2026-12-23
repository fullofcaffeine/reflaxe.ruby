package views;

import rails.action_view.HtmlNode;

typedef DefaultLocals = {
	var size:Int;
	var none:Null<Int>;
	var some:Null<Int>;
	var title:String;
	var counts:Array<Null<Int>>;
}

/** Default arguments of view-local helpers (haxe_ruby-5ef1.67): null and a missing argument both get the default value. **/
@:railsTemplate("values/_defaults")
@:railsTemplateAst("render")
class DefaultsView {
	static function label(n:Null<Int> = 5):String {
		return "L" + n;
	}

	static function name(prefix:String, ?suffix:String, times:Int = 2):String {
		return prefix + (suffix == null ? "-" : suffix) + times;
	}

	static function shout(text:String = "none", loud:Bool = true):String {
		return loud ? text.toUpperCase() : text;
	}

	static function nested(n:Null<Int> = 3):String {
		return label(n) + label();
	}

	static function twice(n:Null<Int> = 8):String {
		return n + "," + n;
	}

	static function doubled(n:Int = 4):Int {
		return n * 2;
	}

	static function badge(n:Null<Int> = 7):HtmlNode {
		return <b>${n}</b>;
	}

	public static function render(locals:DefaultLocals):HtmlNode {
		return <section title=${label(locals.none)}>
			<i id="null">${label(null)}</i>
			<i id="omitted">${label()}</i>
			<i id="null-local">${label(locals.none)}</i>
			<i id="local">${label(locals.some)}</i>
			<i id="literal">${label(3)}</i>
			<i id="int">${label(locals.size)}</i>
			<i id="sum">${label(locals.size + 1)}</i>
			<i id="first-only">${name("a")}</i>
			<i id="two">${name("a", "b")}</i>
			<i id="skipped">${name("a", 9)}</i>
			<i id="all">${name("a", null, 9)}</i>
			<i id="text">${shout(locals.title)}</i>
			<i id="text-literal">${shout("low", false)}</i>
			<i id="value">${locals.counts.map(label).join(",")}</i>
			<i id="closure">${locals.counts.map(n -> label(n)).join(",")}</i>
			<i id="outside">${label(locals.counts[9])}</i>
			<i id="nested">${nested(locals.none)}</i>
			<i id="branch">${locals.size > 1 ? (locals.size > 2 ? label(locals.none) : "") : ""}</i>
			<i id="doubled">${doubled(locals.size)}</i>
			<i id="doubled-omitted">${doubled()}</i>
			<i id="once">${twice(locals.counts.pop())}</i>
			<i id="once-null">${twice(locals.counts.pop())}</i>
			<i id="once-after">${locals.counts.length}</i>
			<i id="other-view">${Shared.tagged(null)}</i>
			<i id="other-view-omitted">${Shared.tagged()}</i>
			<u id="markup">${badge()}${badge(null)}${badge(locals.none)}${badge(locals.some)}${badge(locals.counts.pop())}</u>
		</section>;
	}
}

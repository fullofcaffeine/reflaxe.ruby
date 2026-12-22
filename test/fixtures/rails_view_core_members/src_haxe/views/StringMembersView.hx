package views;

import rails.action_view.HtmlNode;

// Each `id` is the key of the same expression in `../../oracle/Oracle.hx`.
@:railsTemplate("members/_strings")
@:railsTemplateAst("render")
class StringMembersView {
	public static function render(locals:MemberLocals):HtmlNode {
		return <section>
			<p id="upper">${locals.name.toUpperCase()}</p>
			<p id="lower">${locals.name.toLowerCase()}</p>
			<p id="to-string">${locals.name.toString()}</p>
			<p id="char-at">${locals.name.charAt(1)}</p>
			<p id="char-at-end">${locals.name.charAt(99)}</p>
			<p id="char-code">${locals.name.charCodeAt(1)}</p>
			<p id="substr">${locals.name.substr(-3)}</p>
			<p id="substr-count">${locals.name.substr(1, locals.limit - 4)}</p>
			<p id="substring">${locals.name.substring(4, 1)}</p>
			<p id="index">${locals.name.indexOf("l", 4)}</p>
			<p id="last-index">${locals.name.lastIndexOf("l")}</p>
			<p id="from-code">${String.fromCharCode(locals.limit + 60)}</p>
			<p id="chain">${locals.name.charAt(0).toUpperCase() + locals.name.substr(1)}</p>
			<p id="receiver">${(locals.name + "!").toUpperCase()}</p>
			<p id="helper">${initial(locals.name)}</p>
			<p id="helper-receiver">${initial(locals.name).toLowerCase()}</p>
			<p id="escaped">${locals.html.toUpperCase()}</p>
			<p id="escaped-part">${locals.html.substr(0, 4)}</p>
			<p id="escaped-char">${locals.html.charAt(0)}</p>
			<p id="escaped-same">${locals.html.toString()}</p>
			<b title=${locals.html.toLowerCase()}>attribute</b>
			<if ${locals.name.indexOf("W") != -1}><i id="found">yes</i></if>
			<if ${!(locals.name.indexOf("W") > 0)}><i id="missing">no</i></if>
		</section>;
	}

	static function initial(name:String):String {
		return name.charAt(0).toUpperCase();
	}
}

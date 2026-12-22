package views;

import rails.action_view.FlashMessages;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import views.Rules.Fragments;

@:railsTemplate("grouping/_guards")
@:railsTemplateAst("render")
class GuardsView {
	static function hidden(shown:Bool):Bool {
		return !shown;
	}

	static function either(first:Bool, second:Bool):Bool {
		return first || second;
	}

	public static function render(locals:GuardLocals):HtmlNode {
		return <section>
			<if ${!(locals.admin || locals.owner)}><i id="not-or">guest</i></if>
			<if ${!(locals.admin && locals.owner)}><i id="not-and">partial</i></if>
			<if ${(locals.admin || locals.owner) && !locals.locked}><i id="or-and">edit</i></if>
			<if ${locals.locked == (locals.admin == locals.owner)}><i id="equal-equal">same</i></if>
			<if ${!(locals.used > 3 && locals.limit > 3)}><i id="not-compare">room</i></if>
			<if ${hidden(locals.admin || locals.owner)}><i id="helper">hidden</i></if>
			<if ${!either(locals.admin, locals.owner)}><i id="helper-body">neither</i></if>
			<if ${Rules.denied(locals.admin || locals.owner)}><i id="inline">denied</i></if>
			<if ${!Fragments.either(locals.admin, locals.owner)}><i id="fragment">fragment</i></if>
			<if ${!Fragments.either(locals.admin && locals.locked, locals.owner)}><i id="fragment-operand">operand</i></if>
			<if ${!FlashMessages.hasMessage()}><i id="no-flash">quiet</i></if>
		</section>;
	}
}

@:railsTemplate("grouping/_values")
@:railsTemplateAst("render")
class ValuesView {
	public static function render(locals:GuardLocals):HtmlNode {
		return <section title=${!(locals.admin || locals.owner)}>
			<i id="times">${locals.limit * (locals.used + 1)}</i>
			<i id="minus">${locals.limit - (locals.used - 1)}</i>
			<i id="inline-minus">${Rules.left(locals.limit, locals.used - 1)}</i>
			<i id="negative">${-(locals.used + 1)}</i>
			<i id="text">${Std.string(locals.limit - locals.used)}</i>
			<i id="text-bool">${Std.string(locals.admin || locals.owner)}</i>
			<i id="negative-text">${Std.string(-locals.used)}</i>
			<i id="concat">${"left: " + (locals.limit - (locals.used - 1))}</i>
			<i id="receiver">${(locals.admin ? locals.title : "none").toUpperCase()}</i>
			<i id="receiver-null">${(locals.nick ?? locals.title).toUpperCase()}</i>
			<i id="receiver-concat">${(locals.title + "!").length}</i>
			<i id="argument">${locals.title.charAt(locals.limit - (locals.used - 1) - locals.used)}</i>
			<i id="fragment">${Fragments.digits(locals.limit * 10)}</i>
			<i id="index">${(locals.admin ? locals.names : locals.others)[(locals.used + 1) & 1]}</i>
			<ul><for ${name in (locals.admin && !(locals.owner || locals.locked) ? locals.names : locals.others)}><li>${name}</li></for></ul>
			<link_to url="/items" title=${!(locals.owner && locals.locked) ? "open" : "closed"}>${locals.used}${locals.limit} items</link_to>
			<truncate text=${locals.title} length=${2 * (locals.used + 3)} />
			<partial template=${Template.of(NoticeView)} locals=${{shown: !(locals.admin || locals.locked), left: locals.limit - (locals.used - 1)}} />
		</section>;
	}
}

@:railsTemplate("grouping/_notice")
@:railsTemplateAst("render")
class NoticeView {
	public static function render(locals:{shown:Bool, left:Int}):HtmlNode {
		return <em><if ${locals.shown}>${locals.left}</if></em>;
	}
}

// The operand order already gives the right value here, so no parentheses are added.

@:railsTemplate("grouping/_plain")
@:railsTemplateAst("render")
class PlainView {
	public static function render(locals:GuardLocals):HtmlNode {
		return <section>
			<p>${locals.admin && (locals.owner && !locals.locked)}</p>
			<p>${(locals.admin && locals.owner) || locals.locked}</p>
			<p>${!locals.admin == locals.owner}</p>
			<p>${locals.used + (locals.limit - 1)}</p>
			<p>${(locals.used * 2) + 1 < (locals.limit - 1)}</p>
			<p>${-(locals.used * locals.limit)}</p>
			<p>${(locals.used & 1) == 0}</p>
			<p>${Std.string(-1)}</p>
			<p>${locals.title.length - 1}</p>
		</section>;
	}
}

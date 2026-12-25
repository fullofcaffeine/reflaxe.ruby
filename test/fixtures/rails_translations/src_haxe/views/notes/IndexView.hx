package views.notes;

import i18n.Texts;
import rails.I18n;
import rails.action_view.HtmlNode;
import ruby.Date as RubyDate;

typedef IndexLocals = {
	var name:String;
	var count:Int;
	var status:String;
	var due:RubyDate;
}

@:railsTemplate("notes/index")
@:railsTemplateAst("render")
class IndexView {
	public static function render(locals:IndexLocals):HtmlNode {
		return <section lang=${I18n.locale}>
			<h1 title=${Texts.notes.index.title()}>${Texts.notes.index.greeting({firstName: locals.name})}</h1>
			<p id="intro">${Texts.notes.index.introHtml({name: locals.name})}</p>
			<p id="count">${Texts.notes.index.count({count: locals.count})}</p>
			<p id="count-html">${Texts.notes.index.countHtml({count: locals.count, author: locals.name})}</p>
			<p id="total">${Texts.notes.index.total({amount: locals.count * 1.5})}</p>
			<p id="due">${Texts.notes.index.due({day: I18n.l(locals.due, Texts.date.formats.day)})}</p>
			<p id="status">${I18n.lookup(Texts.notes.statuses, locals.status, "?")}</p>
			<p id="english">${Texts.notes.index.onlyInEnglish()}</p>
			<if ${locals.count == 1}>
				<em>${locals.count == 1 ? Texts.notes.statuses.done() : Texts.notes.statuses.open()}</em>
			</if>
			<ul>
				<for ${day in Texts.notes.days()}>
					<li>${day}</li>
				</for>
			</ul>
			<a href="/notes/new">${label("+ ")}</a>
		</section>;
	}

	static function label(prefix:String):String {
		return prefix + Texts.notes.new_.title();
	}
}

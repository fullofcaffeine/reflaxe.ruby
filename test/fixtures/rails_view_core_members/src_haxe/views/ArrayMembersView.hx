package views;

import rails.action_view.HtmlNode;
import rails.action_view.Template;

@:railsTemplate("members/_arrays")
@:railsTemplateAst("render")
class ArrayMembersView {
	public static function render(locals:MemberLocals):HtmlNode {
		return <section>
			<p id="contains">${locals.tags.contains("a")}</p>
			<p id="contains-not">${locals.counts.contains(locals.limit)}</p>
			<p id="index">${locals.tags.indexOf("c")}</p>
			<p id="last-index">${locals.tags.lastIndexOf("a", 0)}</p>
			<p id="text">${locals.tags.toString()}</p>
			<p id="copy">${locals.tags.copy().join(" ")}</p>
			<p id="slice">${locals.tags.slice(1).join(" ")}</p>
			<p id="push">${locals.tags.copy().push("q")}</p>
			<p id="remove">${locals.tags.copy().remove("a")}</p>
			<p id="splice">${locals.tags.copy().splice(0, 2).join(" ")}</p>
			<if ${!locals.tags.contains("a")}><i id="absent">absent</i></if>
			<ul><for ${tag in locals.tags.slice(1)}><li>${tag.toUpperCase()}</li></for></ul>
			<partial template=${Template.of(TagView)} locals=${{tag: locals.tags[0].toUpperCase(), known: locals.tags.contains("b")}} />
		</section>;
	}
}

@:railsTemplate("members/_tag")
@:railsTemplateAst("render")
class TagView {
	public static function render(locals:{tag:String, known:Bool}):HtmlNode {
		return <em id="partial"><if ${locals.known}>${locals.tag}</if></em>;
	}
}

// Ruby has these members too, and a view keeps its direct call (docs/profiles.md).

@:railsTemplate("members/_direct")
@:railsTemplateAst("render")
class DirectMembersView {
	public static function render(locals:MemberLocals):HtmlNode {
		return <section>
			<p>${locals.name.split(" ").join("-")}</p>
			<p>${locals.tags.slice(0, 2).length}</p>
			<p>${locals.tags.concat(["d"]).length}</p>
		</section>;
	}
}

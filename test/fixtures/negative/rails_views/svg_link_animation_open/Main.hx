import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;

typedef LinkLocals = {url:String, name:String, id:Int, moves:Bool};

/** The first three animations can write a URL that the source does not fix. The others are correct. **/
@:railsTemplate("links/_icon")
@:railsTemplateAst("render")
class IconView {
	public static function render(locals:LinkLocals):HtmlNode {
		return <svg>
			<animate attributeName=${locals.name} to=${locals.url} dur="1s" />
			<animate attributeName=${locals.name} values=${locals.url} dur="1s" />
			<a href="/start"><set attributeName="href" to=${"/" + locals.url} /></a>
			<a href="/start"><set attributeName="href" to="/end" /></a>
			<a href="/start"><set attributeName="href" to=${"/todos/" + locals.url} /></a>
			<a href="/start"><set attributeName="xlink:href" to=${SafeUrl.checked(locals.url)} /></a>
			<a href="/start"><animate attributeName="href" from=${SafeUrl.unchecked(locals.url)} to="/end" dur="1s" /></a>
			<a href="/start"><animate attributeName="href" values=${SafeUrl.unchecked(locals.url)} dur="1s" /></a>
			<a href="/start"><animate attributeName="href" values=${"/todos/" + locals.id + (locals.moves ? ";/a" : ";/b")} dur="1s" /></a>
			<circle r="4"><animate attributeName="r" values=${locals.url} to=${locals.name} dur="1s" /></circle>
			<circle r="4"><animate attributeName=${locals.moves ? "cx" : "cy"} to=${locals.url} dur="1s" /></circle>
			<circle r="4"><animate attributeName=${locals.name} to="4" dur="1s" /></circle>
			<g><animateTransform attributeName="transform" to=${locals.url} dur="1s" /></g>
		</svg>;
	}
}

class Main {
	static function main() {}
}

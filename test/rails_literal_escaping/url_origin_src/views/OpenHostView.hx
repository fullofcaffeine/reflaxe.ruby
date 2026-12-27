package views;

import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;
import rails.routing.RouteParam;
import views.OriginRoutes;

typedef OpenHostLocals = {
	var value:String;
	var rel:String;
	var archived:Bool;
	var port:Int;
	var theme:SafeUrl;
}

// URL forms that earlier releases accepted, and whose host the source leaves
// open. Each element gives exactly one warning in major 1, and
// `-D reflaxe_ruby_strict_url_origins` makes it an error.

@:railsTemplate("origin/_open_host")
@:railsTemplateAst("render")
class OpenHostView {
	public static function render(locals:OpenHostLocals):HtmlNode {
		return <section>
			<a id="host" href=${"https://example.com" + locals.value}>host</a>
			<a id="host-interpolated" href=${'https://example.com${locals.value}/x'}>interpolation</a>
			<a id="host-missing" href=${"https:" + locals.value}>scheme</a>
			<a id="host-slashes" href=${"https://" + locals.value + ".example.com/"}>subdomain</a>
			<a id="host-port" href=${"https://example.com:" + locals.value}>port</a>
			<a id="three-slashes" href=${"///" + locals.value}>three slashes</a>
			<a id="word" href=${(locals.archived ? "todo" : "note") + "-" + locals.value}>word</a>
			<a id="branch-host" href=${(locals.archived ? "/a" : "//") + "h" + locals.value}>host after a conditional</a>
			<a id="branch-number" href=${(locals.archived ? "/a" : "//") + locals.port + locals.value}>number after a conditional</a>
			<img id="host-image" src=${"https://cdn.example" + locals.value} alt="" />
			<a id="root" href=${OriginRoutes.rootPath() + "/notes/" + locals.value}>root</a>
			<a id="root-number" href=${OriginRoutes.rootPath() + "/" + locals.port + "-" + locals.value}>root and number</a>
			<a id="root-literal" href=${OldOriginRoutes.rootPath() + "/notes"}>old root</a>
			<a id="glob" href=${OriginRoutes.pagePath(locals.value)}>glob</a>
			<a id="glob-model" href=${OriginRoutes.pagePath(RouteParam.model(locals.value))}>glob of a model value</a>
			<link id="rel" rel=${locals.rel} href=${SafeUrl.checked(locals.value)} />
			<link id="theme" rel="alternate Stylesheet" href=${locals.theme} />
			<meta id="refresh" http-equiv="refresh" content=${"0;url=" + locals.value} />
			<meta id="refresh-whole" http-equiv="Refresh" content=${locals.value} />
			<meta id="refresh-slash" http-equiv="refresh" content=${"0;url=/" + locals.value} />
		</section>;
	}
}

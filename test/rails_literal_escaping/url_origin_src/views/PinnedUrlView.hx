package views;

import rails.action_view.H;
import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;
import views.OriginRoutes;

typedef PinnedUrlLocals = {
	var value:String;
	var archived:Bool;
	var port:Int;
	var names:Array<String>;
}

// URL forms whose host the source fixes. None of them may give a message.
//
// The smoke test renders the view with hostile values and resolves each URL as
// a browser does. The `expected-host` of each element is the host that it must
// have; the elements with `any` take a checked URL, where the host is free and
// only the scheme is fixed.

@:railsTemplate("origin/_pinned")
@:railsTemplateAst("render")
class PinnedUrlView {
	public static function render(locals:PinnedUrlLocals):HtmlNode {
		return <section>
			<a data-expected-host="example.com" href=${"https://example.com/" + locals.value}>host ended</a>
			<a data-expected-host="example.com" href=${'https://example.com/${locals.value}'}>interpolation</a>
			<a data-expected-host="example.com" href=${"https://example.com" + OriginRoutes.todosPath()}>host and helper</a>
			<a data-expected-host="example.com" href=${"https://example.com" + OriginRoutes.notesPath()}>host and helper without a path</a>
			<a data-expected-host="localhost" href=${"http://localhost:" + locals.port + "/" + locals.value}>number as port</a>
			<a data-expected-host="app.test" href=${OriginRoutes.todosPath() + "/" + locals.value}>helper, slash, value</a>
			<a data-expected-host="app.test" href=${OriginRoutes.todosPath() + locals.value}>helper and value</a>
			<a data-expected-host="app.test" href=${OriginRoutes.todoPath(locals.port) + "/" + locals.value}>helper with a parameter</a>
			<a data-expected-host="app.test" href=${OriginRoutes.entryPath(locals.port) + "/" + locals.value}>helper with an optional first segment</a>
			<a data-expected-host="app.test" href=${OriginRoutes.entryPath(locals.value) + locals.value}>helper with an optional first segment and a value</a>
			<a data-expected-host="app.test" href=${OriginRoutes.pagePath("docs/" + locals.value)}>glob after a literal</a>
			<a data-expected-host="app.test" href=${OriginRoutes.pagePath(locals.archived ? "a" : "b/" + locals.value)}>glob after a conditional literal</a>
			<a data-expected-host="app.test" href=${OriginRoutes.pagePath(locals.port)}>number as a glob</a>
			<a data-expected-host="app.test" href=${OriginRoutes.pageUrl(locals.value)}>url helper of a glob</a>
			<a data-expected-host="app.test" href=${OriginRoutes.homeUrl() + locals.value}>url helper and value</a>
			<a data-expected-host="app.test" href=${OriginRoutes.rootPath() + "notes/" + locals.value}>root without a second slash</a>
			<a data-expected-host="app.test" href=${OldOriginRoutes.rootPath() + "notes/" + locals.value}>old root</a>
			<a data-expected-host="app.test" href=${OriginRoutes.notesPath() + "/" + locals.port + "-" + locals.value}>helper without a path, then a number</a>
			<a data-expected-host="app.test" href=${OriginRoutes.notesPath() + "/edit/" + locals.value}>helper without a path</a>
			<a data-expected-host="app.test" href=${(locals.archived ? "/a/" : "/b/") + locals.value}>conditional head</a>
			<a data-expected-host="app.test" href=${"/" + (locals.archived ? "a" : "b") + "/" + locals.value}>conditional segment</a>
			<a data-expected-host="app.test" href=${"./" + (locals.archived ? "todo" : "note") + "-" + locals.value}>relative word</a>
			<a data-expected-host="app.test" href=${(locals.archived ? OriginRoutes.todosPath() : "/b") + "/" + locals.value}>conditional helper</a>
			<a data-expected-host="app.test" href=${OriginRoutes.notesPath() + (locals.archived ? "?a=1" : "")}>conditional query</a>
			<a data-expected-host="any" href=${SafeUrl.checked("https://" + locals.value + ".example.com/")}>checked host</a>
			<link rel="stylesheet" data-expected-host="app.test" href=${"/themes/" + locals.value} />
			<link rel="stylesheet" data-expected-host="cdn.example" href=${"https://cdn.example/" + locals.value} />
			<link rel="icon" data-expected-host="any" href=${SafeUrl.checked(locals.value)} />
			<link rel="preload" data-expected-host="any" href=${SafeUrl.checked(locals.value)} />
			<link rel="stylesheet" data-expected-host="reviewed" href=${SafeUrl.unchecked(SafeUrl.checked(locals.value))} />
			<iframe data-expected-host="player.example" src=${"https://player.example/embed/" + locals.value}></iframe>
			<iframe data-expected-host="player.example" src=${SafeUrl.checked("https://player.example/" + locals.value)}></iframe>
			<iframe data-expected-host="app.test" src=${OriginRoutes.todoPath(locals.port)}></iframe>
			<iframe data-expected-host="reviewed" src=${SafeUrl.unchecked(SafeUrl.checked(locals.value))}></iframe>
			<turbo_frame id="notes" data-expected-host="app.test" src=${OriginRoutes.notesPath()}>Loading</turbo_frame>
			<meta http-equiv="refresh" data-expected-host="app.test" content=${"0;url=" + OriginRoutes.todosPath()} />
			<meta http-equiv="refresh" data-expected-host="app.test" content=${locals.port + "; URL=/notes/" + locals.value} />
			<meta http-equiv="refresh" data-expected-host="any" content=${"0;url=" + SafeUrl.checked(locals.value)} />
			<meta http-equiv="refresh" content=${locals.port} />
			<meta name="description" content=${locals.value} />
			${H.each(locals.names, name -> {
				return H.el("b", [], [H.expr(name)]);
			})}
		</section>;
	}
}

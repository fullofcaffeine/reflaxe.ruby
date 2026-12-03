package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkRouteHelperSlashJoinLocals = {
	var slug:String;
}

@:native("self")
extern class SlashJoinRoutes {
	@:native("root_path")
	public static function rootPath():String;
}

// Negative fixture: this file must NOT compile.
//
// `root_path` returns `/`, so `rootPath() + "/" + slug` is `//` + slug and the
// slug names the host. A literal path segment between them, such as
// `rootPath() + "notes/" + slug`, or a route helper that takes the slug, is
// accepted.

@:railsTemplate("invalid/_unsafe_sink_route_helper_slash_join")
@:railsTemplateAst("render")
class UnsafeSinkRouteHelperSlashJoinView {
	public static function render(locals:UnsafeSinkRouteHelperSlashJoinLocals):HtmlNode {
		return <a href=${SlashJoinRoutes.rootPath() + "/" + locals.slug}>Note</a>;
	}
}

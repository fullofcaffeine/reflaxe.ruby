package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkRouteHelperJoinLocals = {
	var next:String;
}

@:native("self")
extern class JoinRoutes {
	@:native("root_path")
	public static function rootPath():String;
}

// Negative fixture: this file must NOT compile.
//
// A route helper can return exactly `/` (`root_path`), so a String value
// right after it has the hazard of `"/" + value`. A literal between them,
// such as `rootPath() + "?next=" + next`, is accepted.

@:railsTemplate("invalid/_unsafe_sink_route_helper_join")
@:railsTemplateAst("render")
class UnsafeSinkRouteHelperJoinView {
	public static function render(locals:UnsafeSinkRouteHelperJoinLocals):HtmlNode {
		return <link_to text="Continue" url=${JoinRoutes.rootPath() + locals.next} />;
	}
}

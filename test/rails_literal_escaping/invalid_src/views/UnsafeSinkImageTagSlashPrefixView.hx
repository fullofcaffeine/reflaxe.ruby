package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkImageTagSlashPrefixLocals = {
	var avatarPath:String;
}

// Negative fixture: this file must NOT compile.
//
// Media sources follow the URL rule, so a lone `/` prefix fails here too:
// `/evil.example/a.png` as the path loads `//evil.example/a.png` from another
// host.

@:railsTemplate("invalid/_unsafe_sink_image_tag_slash_prefix")
@:railsTemplateAst("render")
class UnsafeSinkImageTagSlashPrefixView {
	public static function render(locals:UnsafeSinkImageTagSlashPrefixLocals):HtmlNode {
		return <image_tag src=${"/" + locals.avatarPath} alt="Avatar" />;
	}
}

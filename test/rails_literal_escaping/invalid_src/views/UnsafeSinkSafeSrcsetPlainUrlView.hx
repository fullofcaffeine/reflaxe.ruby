package views;

import rails.action_view.HtmlNode;
import rails.action_view.SafeSrcset;

typedef UnsafeSinkSafeSrcsetPlainUrlLocals = {
	var imageUrl:String;
}

// Negative fixture: this file must NOT compile.
//
// `SafeSrcset.candidates` takes each URL as a literal or a `SafeUrl`.
// Haxe rejects a plain `String` by type.

@:railsTemplate("invalid/_unsafe_sink_safe_srcset_plain_url")
@:railsTemplateAst("render")
class UnsafeSinkSafeSrcsetPlainUrlView {
	public static function render(locals:UnsafeSinkSafeSrcsetPlainUrlLocals):HtmlNode {
		return <img src="/hostile.png" srcset=${SafeSrcset.candidates([{url: locals.imageUrl, descriptor: "2x"}])} alt="note" />;
	}
}

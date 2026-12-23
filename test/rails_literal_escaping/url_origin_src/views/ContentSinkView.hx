package views;

import rails.action_view.H;
import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;

typedef ContentSinkLocals = {
	var archived:Bool;
	var value:String;
}

// Negative fixture: no branch of this file may compile without a message. The
// frames and embedded documents give a warning, every other branch an error.
//
// The browser loads page content from each of these URLs. `SafeUrl.checked`
// fixes the scheme and leaves the host to the value, so a user could select the
// stylesheet, the frame, or the script. The smoke test compiles one branch at a
// time.
//
// The `after_branch` forms are links. A value directly after a conditional can
// finish its scheme or its host.

@:railsTemplate("origin/_content_sink")
@:railsTemplateAst("render")
class ContentSinkView {
	public static function render(locals:ContentSinkLocals):HtmlNode {
		#if (content_sink == "stylesheet")
		return <link href=${SafeUrl.checked(locals.value)} rel="stylesheet" />;
		#elseif (content_sink == "stylesheet_helper")
		return H.stylesheetLinkTag("application", [H.attrExpr("href", SafeUrl.checked(locals.value))]);
		#elseif (content_sink == "iframe")
		return <iframe src=${SafeUrl.checked(locals.value)}></iframe>;
		#elseif (content_sink == "iframe_branch")
		return <iframe src=${locals.value == "" ? "/blank" : SafeUrl.checked(locals.value)}></iframe>;
		#elseif (content_sink == "iframe_string")
		return <iframe src=${locals.value}></iframe>;
		#elseif (content_sink == "frame")
		return H.el("frame", [H.attrExpr("src", SafeUrl.checked(locals.value))], []);
		#elseif (content_sink == "object")
		return <object data=${SafeUrl.checked(locals.value)}></object>;
		#elseif (content_sink == "embed")
		return <embed src=${SafeUrl.checked(locals.value) + "?a=1"} />;
		#elseif (content_sink == "base")
		return <base href=${SafeUrl.checked(locals.value)} />;
		#elseif (content_sink == "turbo_frame")
		return <turbo_frame id="notes" src=${SafeUrl.checked(locals.value)}>Loading</turbo_frame>;
		#elseif (content_sink == "turbo_stream_source")
		return H.el("turbo-stream-source", [H.attrExpr("src", SafeUrl.checked(locals.value))], []);
		#elseif (content_sink == "svg_script")
		return <svg><script href=${SafeUrl.checked(locals.value)}></script></svg>;
		#elseif (content_sink == "script_helper")
		return H.javascriptIncludeTag("application", [H.attrExpr("src", SafeUrl.checked(locals.value))]);
		#elseif (content_sink == "after_branch")
		return <a href=${(locals.archived ? "todo" : "note") + locals.value}>x</a>;
		#elseif (content_sink == "after_branch_slashes")
		return <a href=${(locals.archived ? "//" : "/a") + locals.value}>x</a>;
		#elseif (content_sink == "after_branch_more_slashes")
		return <a href=${(locals.archived ? "//" : "/a") + "/" + locals.value}>x</a>;
		#elseif (content_sink == "after_branch_script")
		return <a href=${(locals.archived ? "javascript" : "a") + ":" + locals.value}>x</a>;
		#end
	}
}

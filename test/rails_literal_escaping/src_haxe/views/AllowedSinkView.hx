package views;

import rails.action_view.HtmlNode;
import rails.action_view.SafeCss;
import rails.action_view.SafeSrcset;
import rails.action_view.SafeUrl;
import rails.action_view.TrustedScript;

typedef AllowedSinkLocals = {
	var website:String;
	var noteSlug:String;
	var reviewedScript:String;
	var accent:String;
	var layer:Int;
}

// Generated-style route extern: Rails names every route helper `*_path` or
// `*_url`, and the compiler accepts such a call at a URL sink.

@:native("self")
extern class SinkRoutes {
	@:native("hostile_notes_path")
	public static function hostileNotesPath():String;
}

// Every allowed form of the sinks that ERB escaping does not protect.
//
// The compiler rejects a plain `String` expression at each of these places
// (see the negative fixtures in `invalid_src`). What stays valid:
// - literal `<script>`/`<style>` text, literal `javascript_tag` content, and
//   literal `on*` handlers;
// - `TrustedScript.unchecked(...)`, the named escape hatch for script text;
// - URL sinks fed by a literal, a route helper, a literal-prefixed path,
//   `SafeUrl.checked(...)` (runtime scheme allow-list), or
//   `SafeUrl.unchecked(...)` (named escape hatch). The literal prefix must
//   also fix the origin: a lone `/` takes a number and not a String, a `//`
//   prefix ends its host, and a route helper is followed by a literal;
// - `style` fed by a literal, `SafeCss.declarations({...})` (compile-time
//   property names, runtime value filter), or `SafeCss.unchecked(...)`;
// - a literal `srcdoc`;
// - `srcset` fed by a literal or `SafeSrcset.candidates([...])`, which takes
//   each URL as a literal or a `SafeUrl`;
// - script sources (`<script src>`, `javascript_include_tag`) fed by a literal
//   or `TrustedScript.unchecked(...)`;
// - image, audio, video and feed sources fed by the same forms as a URL sink.
// The smoke test renders this template with a `javascript:` website and checks
// that the checked links render "#".

@:railsTemplate("hostile/_allowed_sinks")
@:railsTemplateAst("render")
class AllowedSinkView {
	public static function render(locals:AllowedSinkLocals):HtmlNode {
		return <section id="sinks">
			<script>window.railshxLiteral = 1;</script>
			<style>.sinks a { color: teal; }</style>
			<javascript_tag content="window.railshxTag = 2;" />
			<javascript_tag content=${TrustedScript.unchecked(locals.reviewedScript)} />
			<button id="literal-handler" onclick="window.railshxClicked = true">Literal</button>
			<button id="trusted-handler" onclick=${TrustedScript.unchecked(locals.reviewedScript)}>Trusted</button>
			<a id="literal-href" href="/hostile">Literal</a>
			<a id="prefixed-href" href=${"/hostile/" + locals.noteSlug}>Prefixed</a>
			<a id="route-href" href=${SinkRoutes.hostileNotesPath()}>Route</a>
			<a id="numbered-href" href=${"/" + locals.layer}>Numbered</a>
			<a id="host-href" href=${"//cdn.example/" + locals.noteSlug}>Host</a>
			<a id="route-query-href" href=${SinkRoutes.hostileNotesPath() + "?slug=" + locals.noteSlug}>Route query</a>
			<a id="checked-href" href=${SafeUrl.checked(locals.website)}>Checked</a>
			<a id="unchecked-href" href=${SafeUrl.unchecked(locals.website)}>Unchecked</a>
			<img id="literal-data-image" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" alt="pixel" />
			<link_to text="Checked link" url=${SafeUrl.checked(locals.website)} title="checked" />
			<highlight text="plain literal" phrase="literal" sanitize=${false} />
			<p id="literal-style" style="color: teal">Literal</p>
			<p id="safe-style" style=${SafeCss.declarations({color: locals.accent, zIndex: locals.layer, "--note-accent": locals.accent})}>Safe</p>
			<p id="unchecked-style" style=${SafeCss.unchecked(locals.accent)}>Unchecked</p>
			<iframe id="literal-srcdoc" srcdoc="Static document"></iframe>
			<img id="literal-srcset" src="/hostile.png" srcset="/hostile.png 1x, /hostile-large.png 2x" alt="literal" />
			<img id="safe-srcset" src="/hostile.png"
				srcset=${SafeSrcset.candidates([{url: SafeUrl.checked(locals.website), descriptor: "1x"}, {url: "/hostile-large.png", descriptor: "2x"}])}
				alt="safe" />
			<script id="literal-script-src" src="/assets/literal.js"></script>
			<script id="trusted-script-src" src=${TrustedScript.unchecked(locals.reviewedScript)}></script>
			<javascript_include_tag src="application" />
			<javascript_include_tag src=${TrustedScript.unchecked(locals.reviewedScript)} />
			<image_tag src="badge.png" alt="literal" />
			<image_tag src=${SafeUrl.checked(locals.website)} alt="checked" />
			<image_tag src=${"avatars/" + locals.noteSlug + ".png"} alt="prefixed" />
			<audio_tag src=${SafeUrl.checked(locals.website)} />
			<video_tag src=${SinkRoutes.hostileNotesPath()} />
			<auto_discovery_link_tag type="atom" url=${SafeUrl.checked(locals.website)} />
		</section>;
	}
}

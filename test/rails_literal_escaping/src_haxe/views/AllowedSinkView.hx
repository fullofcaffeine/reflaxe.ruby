package views;

import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;
import rails.action_view.TrustedScript;

typedef AllowedSinkLocals = {
	var website:String;
	var noteSlug:String;
	var reviewedScript:String;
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
//   `SafeUrl.unchecked(...)` (named escape hatch).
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
			<a id="checked-href" href=${SafeUrl.checked(locals.website)}>Checked</a>
			<a id="unchecked-href" href=${SafeUrl.unchecked(locals.website)}>Unchecked</a>
			<img id="literal-data-image" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" alt="pixel" />
			<link_to text="Checked link" url=${SafeUrl.checked(locals.website)} title="checked" />
			<highlight text="plain literal" phrase="literal" sanitize=${false} />
		</section>;
	}
}

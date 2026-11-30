/**
	Compiler-made Ruby must not capture user names or print invalid literals.

	The inline `StringTools.htmlEscape` lowering assigned its work value to a Ruby
	local named `out`, so a user local with that name lost its value. A literal
	quote flag now needs no work value, and a run-time flag gets a name from the
	compiler's local allocator, which also avoids a user local named
	`escapedHtml`. Haxe also accepts a Float literal such as `.5`, which Ruby
	rejects without the leading zero.
**/
class HygieneCases {
	static function half(scale:Float):Float {
		return scale * .5;
	}

	public static function run():Void {
		var out = "user-local";
		var escapedHtml = "kept";
		var escaped = StringTools.htmlEscape("<b title=\"x\">&'", true);
		var plain = StringTools.htmlEscape("<i>\"", false);
		var withQuotes = out.length > 3;
		var chosen = StringTools.htmlEscape("<'>", withQuotes) + StringTools.htmlEscape("<'>", !withQuotes);
		Sys.println('html escape: out=$out escapedHtml=$escapedHtml escaped=$escaped plain=$plain chosen=$chosen');
		Sys.println('leading-dot float: ${half(3)} ${half(1) + 5.}');
	}
}

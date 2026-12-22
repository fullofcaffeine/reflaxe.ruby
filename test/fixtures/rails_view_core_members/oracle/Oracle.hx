/**
	The expressions of `StringMembersView` and `ArrayMembersView` on the Haxe
	interpreter, as JSON keyed by view and element id. A template prints an Int,
	a Bool, and a String with their Haxe text, so `render.rb` compares the text.
**/
class Oracle {
	static function main():Void {
		var name = "héllo Wörld";
		var html = "<b title=\"x\">&'</b>";
		var tags = ["b", "a", "c"];
		var counts = [3, 1, 2];
		var limit = 7;
		var strings:Map<String, Dynamic> = [
			"upper" => name.toUpperCase(),
			"lower" => name.toLowerCase(),
			"to-string" => name.toString(),
			"char-at" => name.charAt(1),
			"char-at-end" => name.charAt(99),
			"char-code" => name.charCodeAt(1),
			"substr" => name.substr(-3),
			"substr-count" => name.substr(1, limit - 4),
			"substring" => name.substring(4, 1),
			"index" => name.indexOf("l", 4),
			"last-index" => name.lastIndexOf("l"),
			"from-code" => String.fromCharCode(limit + 60),
			"chain" => name.charAt(0).toUpperCase() + name.substr(1),
			"receiver" => (name + "!").toUpperCase(),
			"helper" => name.charAt(0).toUpperCase(),
			"helper-receiver" => name.charAt(0).toUpperCase().toLowerCase(),
			"escaped" => html.toUpperCase(),
			"escaped-part" => html.substr(0, 4),
			"escaped-char" => html.charAt(0),
			"escaped-same" => html.toString(),
			"title" => html.toLowerCase(),
			"found" => name.indexOf("W") != -1 ? "yes" : null,
			"missing" => !(name.indexOf("W") > 0) ? "no" : null,
		];
		var arrays:Map<String, Dynamic> = [
			"contains" => tags.contains("a"),
			"contains-not" => counts.contains(limit),
			"index" => tags.indexOf("c"),
			"last-index" => tags.lastIndexOf("a", 0),
			"text" => tags.toString(),
			"copy" => tags.copy().join(" "),
			"slice" => tags.slice(1).join(" "),
			"push" => tags.copy().push("q"),
			"remove" => tags.copy().remove("a"),
			"splice" => tags.copy().splice(0, 2).join(" "),
			"absent" => !tags.contains("a") ? "absent" : null,
			"items" => [for (tag in tags.slice(1)) tag.toUpperCase()].join(" "),
			"partial" => tags.contains("b") ? tags[0].toUpperCase() : "",
		];
		Sys.println(haxe.Json.stringify({
			locals: {
				name: name,
				html: html,
				tags: tags,
				counts: counts,
				limit: limit
			},
			strings: texts(strings),
			arrays: texts(arrays)
		}));
	}

	static function texts(values:Map<String, Dynamic>):Dynamic<Null<String>> {
		var out:Dynamic<Null<String>> = {};
		for (key => value in values) {
			Reflect.setField(out, key, value == null ? null : Std.string(value));
		}
		return out;
	}
}

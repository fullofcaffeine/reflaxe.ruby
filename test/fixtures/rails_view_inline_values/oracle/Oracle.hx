import haxe.ds.Option;
import shop.Color;
import shop.Site;

/** The expressions of `InlineViews` on the Haxe interpreter, as JSON. **/
class Oracle {
	static final WARM = Rgb(9, 9, 9);

	static final locals:SiteLocals = {
		website: "a.b",
		count: 3,
		open: true,
		color: Red,
		item: {sub: {name: "deep"}},
		tags: ["p", "q"]
	};

	static function main():Void {
		Sys.println(haxe.Json.stringify({functions: object(functions()), enums: object(enums())}));
	}

	static function bracketed(value:String):String {
		return "[" + value + "]";
	}

	static function siteOf(value:String):String {
		return Site.twice(value);
	}

	static function text(color:Color):String {
		return Std.string(color);
	}

	static function isRed(color:Color):Bool {
		return color == Red;
	}

	static function functions():Map<String, String> {
		return [
			"once" => Site.once(locals.website),
			"twice" => Site.twice(locals.website),
			"nested" => Site.nested(locals.website),
			"early" => Site.early(locals.website),
			"changed" => Site.changed(locals.website),
			"changed-after" => Std.string(locals.website),
			"product" => Std.string(Site.product(locals.count, locals.count + 1)),
			"shadow" => Site.shadow("q", locals.website),
			"from-locals" => Site.fromLocals(locals),
			"host" => Std.string(new Site(locals.website).host()),
			"cast" => Std.string(((locals.website : Site) : String)),
			"deep" => Site.twice(locals.item.sub.name),
			"helper-argument" => bracketed(Site.twice(locals.website)),
			"in-helper" => siteOf(Site.early(locals.website)),
			"concat" => "a" + Site.early(locals.website) + "b",
			"ternary" => Std.string(locals.open ? Site.early(locals.website) : "x"),
			"lambda" => locals.tags.map(tag -> Site.twice(tag + locals.website)).join(" "),
			"condition" => "yes"
		];
	}

	static function enums():Map<String, String> {
		return [
			"arguments" => Std.string(Color.Rgb(1, 2, 3)),
			"local-argument" => Std.string(Rgb(locals.count, 2, 3)),
			"plain" => Std.string(Color.Red),
			"optional" => Std.string(Named(locals.website)),
			"nested" => Std.string(Named("<b>", Rgb(1, 2, 3))),
			"reserved" => Std.string(Class(1)),
			"helper" => text(Rgb(1, 2, 3)),
			"helper-plain" => Std.string(isRed(Red)),
			"equal" => Std.string(locals.color == Red),
			"not-equal" => Std.string(locals.color != Red),
			"enum-equal" => Std.string(Type.enumEq(Rgb(1, 2, 3), Rgb(locals.count, 2, 3))),
			"ternary" => Std.string(locals.open ? Rgb(1, 2, 3) : Red),
			"nested-ternary" => Std.string(locals.open ? (locals.open ? Rgb(1, 2, 3) : Red) : Red),
			"concat" => "c " + Rgb(1, 2, 3),
			"string" => Std.string(Std.string(Rgb(1, 2, 3))),
			"static" => Std.string(WARM),
			"switch" => Std.string(switch (Rgb(locals.count, 2, 3)) {
				case Red: "red";
				case Rgb(r, _, _): "r" + r;
				case _: "other";
			}),
			"join" => [Red, Rgb(1, 2, 3)].join(";"),
			"map" => [1, 2].map(Class).join(";"),
			"function" => Std.string([Class][0](4)),
			"option" => Std.string(Some(3)),
			"condition" => "yes"
		];
	}

	static function object(values:Map<String, String>):haxe.DynamicAccess<String> {
		var out = new haxe.DynamicAccess<String>();
		for (name => value in values) {
			out.set(name, value);
		}
		return out;
	}
}

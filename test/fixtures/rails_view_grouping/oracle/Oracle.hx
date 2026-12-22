/**
	The expressions of `GuardsView`, `ValuesView`, and `PlainView` on the Haxe
	interpreter, as JSON: one row for each combination of the three Bool locals.
	A guard is true when its content is visible.
**/
class Oracle {
	static function main():Void {
		var rows:Array<Dynamic> = [];
		for (bits in 0...8) {
			var admin = bits & 1 != 0;
			var owner = bits & 2 != 0;
			var locked = bits & 4 != 0;
			var used = 5 + bits % 3;
			var limit = 6 - bits % 2 * 4;
			var title = "Sprint report";
			var nick:Null<String> = bits % 2 == 0 ? null : "nick";
			var names = ["ada", "bo"];
			var others = ["cy", "di"];
			var guards:Map<String, Bool> = [
				"not-or" => !(admin || owner),
				"not-and" => !(admin && owner),
				"or-and" => (admin || owner) && !locked,
				"equal-equal" => locked == (admin == owner),
				"not-compare" => !(used > 3 && limit > 3),
				"helper" => !(admin || owner),
				"helper-body" => !(admin || owner),
				"inline" => !(admin || owner),
				"fragment" => !(admin || owner),
				"fragment-operand" => !((admin && locked) || owner),
			];
			var values:Map<String, Dynamic> = [
				"times" => limit * (used + 1),
				"minus" => limit - (used - 1),
				"inline-minus" => limit - (used - 1),
				"negative" => -(used + 1),
				"text" => limit - used,
				"text-bool" => admin || owner,
				"negative-text" => -used,
				"concat" => "left: " + (limit - (used - 1)),
				"receiver" => (admin ? title : "none").toUpperCase(),
				"receiver-null" => (nick ?? title).toUpperCase(),
				"receiver-concat" => (title + "!").length,
				"argument" => title.charAt(limit - (used - 1) - used),
				"fragment" => Std.string(limit * 10).length,
				"index" => (admin ? names : others)[(used + 1) & 1],
			];
			var plain:Array<Dynamic> = [
				admin && (owner && !locked),
				(admin && owner) || locked,
				!admin == owner,
				used + (limit - 1),
				(used * 2) + 1 < (limit - 1),
				-(used * limit),
				(used & 1) == 0,
				-1,
				title.length - 1
			];
			rows.push({
				locals: {
					admin: admin,
					owner: owner,
					locked: locked,
					used: used,
					limit: limit,
					title: title,
					nick: nick,
					names: names,
					others: others
				},
				guards: object(guards),
				values: object([for (key => value in values) key => Std.string(value)]),
				plain: [for (value in plain) Std.string(value)],
				attribute: Std.string(!(admin || owner)),
				items: admin && !(owner || locked) ? names : others,
				link: {
					title: !(owner && locked) ? "open" : "closed",
					text: Std.string(used) + Std.string(limit) + " items"
				},
				length: 2 * (used + 3),
				notice: !(admin || locked) ? Std.string(limit - (used - 1)) : ""
			});
		}
		Sys.println(haxe.Json.stringify(rows));
	}

	static function object<T>(values:Map<String, T>):Dynamic<T> {
		var out:Dynamic<T> = {};
		for (key => value in values) {
			Reflect.setField(out, key, value);
		}
		return out;
	}
}

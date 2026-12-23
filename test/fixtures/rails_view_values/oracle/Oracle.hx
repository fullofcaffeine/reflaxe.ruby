import shop.Goods;

/** The expressions of `ValueViews` on the Haxe interpreter, as JSON. **/
class Oracle {
	static function main():Void {
		Sys.println(haxe.Json.stringify({
			values: object(values()),
			helpers: object(helpers()),
			state: object(state())
		}));
	}

	static function values():Map<String, String> {
		var csv = "x,y,,";
		var empty = "";
		var tags = ["a", "b", "c"];
		var rate = 1.0;
		var any:Dynamic = 3;
		var anyText:Dynamic = "hello";
		var anyList:Dynamic = [1, 2];
		var item = {v: 1};
		var sameItem = item;
		var copiedItem = {v: 1};
		var mixed = [Goods.mixed(), Goods.mixed()];
		var color = [Goods.color(), Goods.color()];
		return [
			"split" => Std.string(csv.split(",").length),
			"split-join" => csv.split(",").join("|"),
			"split-empty" => Std.string(empty.split(",").length),
			"split-spaces" => Std.string("a  b".split(" ").length),
			"slice" => tags.slice(1, 2).join("|"),
			"slice-end" => tags.slice(-2, -1).join("|"),
			"slice-outside" => Std.string(tags.slice(5, 9).length),
			"slice-start" => tags.slice(0, 2).join("|"),
			"concat" => Std.string(tags.concat(["d"]).length),
			"concat-after" => Std.string(tags.length),
			"join-floats" => [1.0, 2.5].join(" "),
			"half" => Std.string(rate * .5 > .25),
			"below" => Std.string(-.5),
			"is-int" => Std.string(Std.isOfType(any, Int)),
			"is-float" => Std.string(Std.isOfType(any, Float)),
			"is-bool" => Std.string(Std.isOfType(any, Bool)),
			"is-string" => Std.string(Std.isOfType(anyText, String)),
			"price" => Std.string(Goods.price()),
			"price-text" => Std.string(Goods.price()),
			"price-concat" => "for " + Goods.price(),
			"tag" => Std.string(Goods.tag()),
			"color" => Std.string(Goods.color()),
			"mixed" => Std.string(Goods.mixed()),
			"stock" => Std.string(Goods.stock()),
			"date" => Std.string(Date.fromString("2026-01-02 03:04:05")),
			"untyped-date" => Std.string(Goods.untypedDate()),
			"untyped-upper" => anyText.toUpperCase(),
			"untyped-index" => Std.string(anyText.indexOf("l")),
			"untyped-contains" => Std.string(anyList.contains(2)),
			"untyped-join" => anyList.join("|"),
			"same-list" => Std.string(tags == tags),
			"equal-list" => Std.string(tags == ["a", "b", "c"]),
			"other-list" => Std.string(tags != ["a", "b", "c"]),
			"equal-mixed" => Std.string(mixed[0] == mixed[1]),
			"equal-color" => Std.string(color[0] == color[1]),
			"equal-text" => Std.string(anyText == "hello"),
			"same-item" => Std.string(item == sameItem),
			"copied-item" => Std.string(item == copiedItem)
		];
	}

	static function helpers():Map<String, String> {
		var tags = ["a", "b", "c"];
		var twice = (value:String) -> value + "," + value;
		var orNone = (value:Null<String>) -> value == null ? "none" : value;
		var bracketed = (value:String) -> "<" + value + ">";
		var reversed = (first:Int, second:String) -> second + first;
		var unread = (value:String) -> "k";
		var stepped = (value:Int) -> (value += 1) * value;
		var words = ["x", "<y>"];
		var out:Map<String, String> = [];
		// One statement for each expression, in the order of the view.
		out["twice"] = twice(tags.copy().pop());
		out["outer"] = twice(tags.copy().pop());
		out["popped"] = twice(tags.pop());
		out["popped-after"] = Std.string(tags.length);
		out["or-none"] = orNone(tags.pop());
		out["or-none-after"] = Std.string(tags.length);
		out["unread"] = unread(Std.string(tags.push("p"))) + tags.length;
		out["bracketed"] = bracketed(tags.pop());
		out["reversed"] = reversed(tags.length, tags.pop());
		out["random"] = "true";
		out["stepped"] = Std.string(stepped(3));
		out["count-after"] = "3";
		out["nested"] = twice(Std.string(tags.push("n")));
		out["words"] = words.join("|");
		out["words-nested"] = words.join("|");
		out["size"] = "5";
		out["unit"] = "kg";
		out["name"] = "A";
		out["hour"] = "3601";
		out["title"] = "AB!";
		out["shared"] = bracketed("q");
		out["shared-nested"] = bracketed("q");
		out["shared-map"] = ["S", "<L>"].map(bracketed).join("");
		return out;
	}

	static function state():Map<String, String> {
		var count = 3;
		var other = 4;
		var csv = "x,y,,";
		var out:Map<String, String> = [];
		out["title"] = Std.string(other++);
		out["after-title"] = Std.string(other);
		out["post"] = Std.string(count++);
		out["post-after"] = Std.string(count);
		out["pre"] = Std.string(--count);
		out["add"] = Std.string(count += 5);
		out["add-after"] = Std.string(count);
		out["text"] = csv += "!";
		out["text-after"] = csv;
		out["nested"] = Std.string(count++);
		out["nested-assign"] = Std.string(count = 9);
		out["nested-after"] = Std.string(count);
		out["concat"] = "n" + count++;
		if (count++ == 10) {
			out["condition"] = Std.string(count);
		}
		out["loop"] = [for (tag in ["a", "b", "c"]) tag + count++].join(" ");
		return out;
	}

	static function object<T>(values:Map<String, T>):Dynamic<T> {
		var out:Dynamic<T> = {};
		for (key => value in values) {
			Reflect.setField(out, key, value);
		}
		return out;
	}
}

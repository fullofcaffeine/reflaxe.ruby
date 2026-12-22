/**
	The expressions of `ReportViews` on the Haxe interpreter, as JSON: one row
	for each set of locals.
**/
class Oracle {
	static function main():Void {
		var rows:Array<Dynamic> = [];
		for (done in [7, -7, 10, 1, 0]) {
			for (open in [true, false]) {
				for (admin in [true, false]) {
					rows.push(row(done, open, admin));
				}
			}
		}
		Sys.println(haxe.Json.stringify(rows));
	}

	static function row(done:Int, open:Bool, admin:Bool):Dynamic {
		var total = 4;
		var rate = done == 10 ? 2.0 : 2.46;
		var price = 7.0;
		var any:Dynamic = done;
		var fixed:haxe.Int32 = done == 7 ? 2147483647 : done;
		var name = "<script>x</script>";
		var nick:Null<String> = admin ? "nick" : null;
		var tags = ["a", "b"];
		var log = [""];
		var label = (value:String) -> "<" + value + ">!";
		var stepped = (value:Int) -> (value + 1) * (value + 1);
		var state = (open:Bool, value:String) -> open ? (value == "x" ? "x-open" : label(value)) : "closed";
		var locals = {
			done: done,
			total: total,
			rate: rate,
			price: price,
			any: any,
			fixed: (fixed : Int),
			name: name,
			nick: nick,
			tags: tags,
			log: log.copy(),
			open: open,
			admin: admin
		};
		var values:Map<String, String> = [
			"quotient" => Std.string(done / 2),
			"quotient-local" => Std.string(done / total),
			"percent" => Std.string(done * 100 / total),
			"chain" => Std.string(done / 2 + 1),
			"negative" => Std.string(-(done / 2)),
			"either" => Std.string(admin ? done / 2 : 0),
			"text" => Std.string(done / 2),
			"concat" => "half: " + done / 2 + "h",
			"helper" => Std.string(done / 2),
			"rounded" => Std.string(Math.round(rate * 10) / 10),
			"largest" => Std.string(Math.max(done, total) / 2),
			"truncated" => Std.string(Std.int(done / 2)),
			"ceiling" => Std.string(Math.ceil(done / 2)),
			"dynamic" => Std.string(any / 2),
			"dynamic-sum" => Std.string(any + 1),
			"compare" => Std.string(done / 2 > 3),
			"left" => Std.string(done << 29),
			"left-count" => Std.string(1 << done),
			"right" => Std.string(done >> 1),
			"right-count" => Std.string(total >> done),
			"unsigned" => Std.string(done >>> 28),
			"fixed" => Std.string(fixed + 1),
			"fixed-product" => Std.string(fixed * fixed)
		];
		var helpers:Map<String, String> = [
			"nested" => open ? (admin ? label(name) : "member") : "closed",
			"nested-condition" => open ? (done > 3 ? "busy" : "free") : "closed",
			"nested-helper" => open ? (admin ? state(admin, name) : "member") : "closed",
			"block" => Std.string(stepped(1 + (2 + done))),
			"once" => Std.string(stepped(4)),
			"log" => "2",
			"lambda" => tags.map(label).join(" "),
			"function" => tags.map(label).join(" "),
			"fallback" => (nick ?? label("none")).toUpperCase(),
			"limit" => Std.string(3 + done)
		];
		return {
			locals: locals,
			values: object(values),
			helpers: object(helpers),
			title: Std.string(done / 2),
			share: "share " + done / total,
			guard: open && admin && done > 3};
	}

	static function object<T>(values:Map<String, T>):Dynamic<T> {
		var out:Dynamic<T> = {};
		for (key => value in values) {
			Reflect.setField(out, key, value);
		}
		return out;
	}
}

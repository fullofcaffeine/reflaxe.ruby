// Haxe infers the type String for a local or a field that a String `+` uses,
// although the value comes from `Dynamic` and can be a number.
class Store {
	public var items:Map<String, Dynamic> = new Map();

	public function new() {}
}

class Main {
	static function any(value:Dynamic):Dynamic
		return value;

	static function both(...values:Dynamic):String
		return values.toArray().join("|");

	static function main() {
		var user = haxe.Json.parse('{"id":7,"name":"Ana","tags":[1,"b"],"rate":1.5,"none":null,"ok":true}');
		Sys.println("id: " + user.id);
		Sys.println("name: " + user.name);
		Sys.println("tag: " + user.tags[0] + user.tags[1]);
		Sys.println("rate: " + user.rate + ", none: " + user.none + ", ok: " + user.ok);
		var line = "user ";
		line += user.id;
		Sys.println(line);
		var id = user.id;
		Sys.println('$id/' + id);

		var sum = any(1) + any(2);
		Sys.println("sum: " + sum);
		var joined = any("a") + 2;
		Sys.println("joined: " + joined);
		var product = any(1) + any(2) * any(3);
		Sys.println("product: " + product);
		var called = any(4);
		Sys.println("called: " + called);
		var local = function(value:Dynamic):Dynamic return value;
		var fromLocal = local(5);
		Sys.println("local: " + fromLocal);
		var picked = if (any(true)) any(4) else "z";
		Sys.println("picked: " + picked);

		var store = new Store();
		store.items["n"] = 1;
		store.items["s"] = "x";
		Sys.println(store.items["n"] + 1);
		Sys.println(store.items["s"] + 1);
		var number = store.items["n"];
		Sys.println(number + 1);
		var text = store.items["s"];
		Sys.println(text + 1);
		var literal:Map<String, Dynamic> = ["n" => 1, "s" => "x"];
		Sys.println(both(literal["n"] + 1, literal["s"] + 1, literal.get("s") + "!"));
	}
}

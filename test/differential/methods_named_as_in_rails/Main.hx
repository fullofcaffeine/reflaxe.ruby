// ActiveRecord has methods such as `create`, `exists`, `order` and `transaction`.
// Other classes have them too. Each method that is written in Haxe keeps its name
// and gets its arguments as they are: `store.exists()` is not `exists?`.
typedef Row = {dueOn:String}

class Factory {
	public static function create(row:Row):String
		return row.dueOn;

	public static function build(row:Row):String
		return row.dueOn;

	public static function where(row:Row):String
		return row.dueOn;

	public static function update(row:Row):String
		return row.dueOn;
}

class Box {
	public function new() {}

	public function create(row:Row):String
		return row.dueOn;

	public function update(row:Row):String
		return row.dueOn;

	public function where(row:Row):String
		return row.dueOn;

	public function assign(row:Row):String
		return row.dueOn;
}

class Store {
	public static function create(row:Row):Array<String>
		return Reflect.fields(row);

	public static function where(row:Row):String
		return haxe.Json.stringify(row);

	public static function order(a:Array<Int>):Int
		return a.length;

	public static function lock(n:Int):Int
		return n + 1;

	public static function exists():Bool
		return true;

	public static function findBy(row:Row):String
		return Reflect.field(row, "dueOn");

	public static function transaction(run:() -> Int, ?retries:Int):Int
		return run() + (retries ?? 0);
}

class Main {
	static function main() {
		var row = {dueOn: "v"};
		Sys.println(Store.create({dueOn: "a"}) + Store.where({dueOn: "b"}) + Store.where(row) + Store.order([1, 2]) + Store.lock(1));
		Sys.println(Store.findBy({dueOn: "z"}));
		Sys.println(Store.transaction(() -> 1, 3));
		Sys.println(Store.exists());
		Sys.println(Factory.create({dueOn: "a"}));
		Sys.println(Factory.build({dueOn: "b"}));
		Sys.println(Factory.where({dueOn: "c"}));
		Sys.println(Factory.update({dueOn: "d"}));
		var box = new Box();
		Sys.println(box.create({dueOn: "e"}) + box.update({dueOn: "f"}) + box.where({dueOn: "g"}) + box.assign({dueOn: "h"}));
		var bag = new Bag();
		var r = {dueOn: "r"};
		Sys.println(bag.get({dueOn: "1"}) + bag.set("k", {dueOn: "2"}) + bag.delete("d") + bag.notice({dueOn: "3"}) + bag.alert({dueOn: "4"}) + bag.route("o"));
		Sys.println(bag.head(3) + bag.param("p", {dueOn: "5"}) + bag.add("a", {dueOn: "6"}) + bag.addUnchecked("u") + bag.attached("x")
			+ bag.attach("y", {dueOn: "7"}) + bag.purge("z"));
		Sys.println(Bag.named("n") + Bag.raise("r") + Shelf.attach("s", r) + Shelf.purge("q") + Shelf.attached("a"));
		var made = {create: function(row:Row):String return row.dueOn, exists: () -> true};
		Sys.println(made.create({dueOn: "m"}) + made.exists());
		var json:Dynamic = haxe.Json.parse("{\"a\":65.0,\"b\":[66.0,8364],\"none\":null}");
		var codes:Array<Int> = json.b;
		var code:Int = json.a;
		Sys.println(String.fromCharCode(json.a) + String.fromCharCode(codes[0]) + String.fromCharCode(codes[1]) + String.fromCharCode(code)
			+ String.fromCharCode(67));
		Sys.println(try String.fromCharCode(json.none) catch (_:Dynamic) "no code");
	}
}

class Bag {
	public function new() {}

	public function get(r:Row):String
		return r.dueOn;

	public function set(k:String, r:Row):String
		return k + r.dueOn;

	public function delete(k:String):String
		return k;

	public function notice(r:Row):String
		return r.dueOn;

	public function alert(r:Row):String
		return r.dueOn;

	public function route(k:String):String
		return k;

	public function head(n:Int):Int
		return n;

	public function param(k:String, r:Row):String
		return k + r.dueOn;

	public function add(k:String, r:Row):String
		return k + r.dueOn;

	public function addUnchecked(k:String):String
		return k;

	public function attached(k:String):String
		return k;

	public function attach(k:String, r:Row):String
		return k + r.dueOn;

	public function purge(k:String):String
		return k;

	public static function named(k:String):String
		return k;

	public static function raise(k:String):String
		return k;

	public static function sattach(k:String, r:Row):String
		return k + r.dueOn;

	public static function attachStatic(k:String):String
		return k;
}

class Shelf {
	public static function attach(k:String, r:Row):String
		return k + r.dueOn;

	public static function purge(k:String):String
		return k;

	public static function attached(k:String):Bool
		return k == "a";
}

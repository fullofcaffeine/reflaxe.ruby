import haxe.Serializer;
import haxe.Unserializer;

class Item {
	public var amount:Int;

	public function new(amount:Int) {
		this.amount = amount;
	}
}

enum Shade {
	Plain;
	Deep(level:Int);
}

/**
	Std classes with static initializers, in a Rails build (haxe_ruby-jlqg.107).

	The initializer of `haxe.Unserializer` creates a private class of its own
	module. That class is nested in Ruby, so it can load only after its owner,
	and the initializer can run only after both. `haxe.EntryPoint` (used by
	`haxe.MainLoop` and `haxe.Timer`) creates a private `Mutex` the same way when
	the build keeps it, as `-dce no` does. The other classes have initializers
	that need no such order.
**/
class Main {
	static function main():Void {
		var text = Serializer.run(["a", "é x"]);
		Sys.println(text);
		Sys.println((Unserializer.run(text) : Array<String>).join("|"));
		var item:Item = Unserializer.run(Serializer.run(new Item(3)));
		Sys.println(item.amount);
		var shades:Array<Shade> = Unserializer.run(Serializer.run([Plain, Deep(4)]));
		Sys.println(shades.join(","));
		Sys.println(Unserializer.DEFAULT_RESOLVER != null);

		haxe.EntryPoint.runInMainThread(() -> Sys.println("main thread"));
		haxe.MainLoop.add(() -> {});
		Sys.println(haxe.MainLoop.hasEvents());

		Sys.println(haxe.crypto.Base64.encode(haxe.io.Bytes.ofString("std")));
		Sys.println(new haxe.Template("::name::!").execute({name: "x"}));
		Sys.println(Xml.parse("<a b=\"1\">&lt;</a>").firstElement().get("b"));
		Sys.println(DateTools.format(new Date(2024, 0, 15, 0, 0, 0), "%Y-%m-%d"));
		Sys.println(Math.round(Math.PI));
		Sys.exit(0);
	}
}

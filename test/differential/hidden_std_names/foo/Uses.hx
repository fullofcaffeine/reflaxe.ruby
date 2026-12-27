package foo;

/** This package has its own Std, Type, Reflect, Sys, Math, Lambda, and StringTools. **/
class Uses {
	static var table:Map<String, Int> = ["a" => 1];

	public static function run(v:Dynamic, f:Float) {
		std.Sys.println(Std.string(3));
		std.Sys.println(std.Std.string(v) + std.Std.int(f) + std.Math.floor(f) + Math.floor(f));
		std.Sys.println(std.Std.isOfType(v, std.String));
		std.Sys.println(std.Std.parseInt("12") + std.Std.random(1));
		std.Sys.println(std.Type.getClassName(Uses));
		std.Sys.println(std.Type.getClassName(Type));
		std.Sys.println(std.Type.enumConstructor(foo.Sys.Off(2)));
		std.Sys.println(std.Type.typeof(v));
		std.Sys.println(std.Reflect.field({a: 5}, "a"));
		std.Sys.println(std.Reflect.fields({a: 5}));
		std.Sys.println(std.Lambda.count([1, 2]));
		std.Sys.println(std.StringTools.trim(" x ") + table.get("a"));
		std.Sys.println(new Type(4).n + Reflect.field(1));
		var g = std.Std.string;
		std.Sys.println(g(5));
		var h:Class<std.Std> = std.Std;
		std.Sys.println(std.Type.getClassName(h));
		switch (foo.Sys.On) {
			case On:
				std.Sys.println("on");
			case Off(n):
				std.Sys.println(n);
		}
		try {
			throw "x";
		} catch (e:String) {
			std.Sys.println(e);
		}
		var r = ~/a(b)/;
		std.Sys.println(r.match("ab") ? r.matched(1) : "no");
		std.Sys.println(std.Date.fromString("2020-01-02").getFullYear());
	}
}

// Ruby looks for a constant in the open modules and in the class before the top level, so a package type named Std or Type, a package part named haxe, a repeated part (app.app), a class named like its
// package, and a private type of the module hide the names that the compiler emits. Haxe code that names the root type by its full path must still get it. From haxe_ruby-jlqg.40.
class Main {
	static function main() {
		foo.Uses.run(7, 2.5);
		new foo.Lambda();
		new foo.StringTools();
		app.haxe.Tool.run();
		Sys.println(app.app.App.fail());
		report.Report.next();
		Sys.println(report.Report.next().id);
		lib.Use.run();
		Sys.println(new Holder().size(2.7));
	}
}

class Holder {
	public function new() {}

	public function size(value:Float):Int {
		return std.Std.int(value) + Std.string("own").length;
	}
}

/** The Ruby constant is `Main::Std`: it hides nothing from `Holder`, but it does from `Main`. **/
private class Std {
	public static function string(value:String):String {
		return value + "!";
	}
}

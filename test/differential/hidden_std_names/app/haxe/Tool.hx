package app.haxe;

/** `module App; module Haxe` hides the root `Haxe` from the code of this class. **/
class Tool extends Base implements Named {
	static var sizes = ["a" => 1];

	public function new() {
		super();
	}

	public static function run():Void {
		var list = new std.List<Int>();
		list.add(1);
		Sys.println(list.length + sizes.get("a"));
		Sys.println(new Tool().name() + Base.tag());
	}

	public function name():String {
		return "tool" + app.app.App.count(2);
	}
}

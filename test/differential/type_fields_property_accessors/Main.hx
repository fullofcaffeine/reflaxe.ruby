// Checks that Type.getInstanceFields and Type.getClassFields list the accessor methods of a
// property (get_x, set_x) and the variables with storage, but not a property without storage,
// as upstream Haxe's TestType.testFields asserts for every target (haxe_ruby-jlqg.85). Also
// checks that the accessors are functions through Reflect, and that Reflect.fields and
// haxe.Json.stringify of an instance still list only the variables.
class VarProps {
	static var SX(get, set):Int;
	@:isVar static var SY(get, set):Int;

	static function get_SX()
		return 1;

	static function set_SX(v:Int)
		return v;

	static function get_SY()
		return SY;

	static function set_SY(v:Int) {
		SY = v;
		return v;
	}

	public var x(get, set):Int;
	@:isVar public var y(get, set):Int;
	public var z(default, set):Int;

	public function new() {
		x = 1;
		y = 2;
		z = 3;
	}

	function get_x()
		return 1;

	function set_x(v:Int)
		return v;

	function get_y()
		return y;

	function set_y(v:Int)
		return y = v;

	function set_z(v:Int)
		return z = v;
}

class SubProps extends VarProps {
	public var w(get, never):Int;

	function get_w()
		return 4;
}

class Main {
	static function sorted(names:Array<String>):String {
		names.sort(Reflect.compare);
		return names.join("|");
	}

	static function main() {
		Sys.println(sorted(Type.getInstanceFields(VarProps)));
		Sys.println(sorted(Type.getClassFields(VarProps)));
		Sys.println(sorted(Type.getInstanceFields(SubProps)));
		Sys.println(sorted(Type.getClassFields(SubProps)));

		var props = new SubProps();
		var names = Type.getInstanceFields(SubProps);
		names.sort(Reflect.compare);
		for (name in names) {
			var value = Reflect.field(props, name);
			Sys.println(name + " " + (Reflect.isFunction(value) ? "function" : Std.string(value)));
		}
		Sys.println(Reflect.callMethod(props, Reflect.field(props, "get_w"), []));
		Sys.println(Reflect.isFunction(Reflect.field(VarProps, "get_SX")));
		Sys.println(sorted(Reflect.fields(props)));
		Sys.println(sorted(Reflect.fields(haxe.Json.parse(haxe.Json.stringify(props)))));
	}
}

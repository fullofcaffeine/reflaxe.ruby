// Checks DateTools.format with a date pattern. From the 2026-11-29 compiler review.
class U {
	public function new() {}

	static function __fmt(s:String):String
		return "<" + s + ">";

	public static function fmt(s:String):String
		return __fmt(s);

	public var _x = 1;
	public var x = 2;
	public var __y = 3;
	public var y = 4;

	public function _m()
		return "_m";

	public function m()
		return "m";

	public function m_()
		return "m_";
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e));
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function main() {
		t("date", () -> {
			var d = new Date(2020, 0, 15, 10, 30, 45);
			p(DateTools.format(d, "%Y-%m-%d"));
		});
	}
}

// Checks names that differ only in leading or trailing underscores, as fields (_x and x, __y
// and y), as methods (_m, m, and m_), and as locals (_a, a, __a, and a_). Each name must keep
// its own value. From the 2026-11-29 compiler review.
class U {
	public var _x = 1;
	public var x = 2;
	public var __y = 3;
	public var y = 4;

	public function new() {}

	public function _m()
		return "_m";

	public function m()
		return "m";

	public function m_()
		return "m_";
}

class Main {
	static function main() {
		var u = new U();
		Sys.println(u._x + u.x * 10 + u.__y * 100 + u.y * 1000);
		Sys.println(u._m() + u.m() + u.m_());
		var _a = 1;
		var a = 2;
		var __a = 3;
		var a_ = 4;
		Sys.println(_a + a * 10 + __a * 100 + a_ * 1000);
	}
}

// String and Array members in HHX template expressions (haxe_ruby-5ef1.56).
// A view prints the Ruby that ordinary code uses for a member: `toUpperCase`
// is `upcase`, not `to_upper_case`. The snapshot case
// `rails_view_core_members` shows the ERB. `scripts/ci/component-smoke.js`
// renders it in Rails and compares each value with `../oracle/Oracle.hx`,
// which runs the same expressions on the Haxe interpreter.
class Main {
	static function main():Void {}
}

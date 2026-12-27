package models;

// Try it: add `var Owner = "owner";`. Haxe stops with
// `Unmatched patterns: Owner` at the `switch` in `User.roleLabel`.
enum abstract Role(String) {
	var Member = "member";
	var Admin = "admin";
	var Maintainer = "maintainer";
	var Guest = "guest";

	// Not an implicit conversion: `role == "admn"` must not compile.
	public inline function toString():String {
		return this;
	}
}

package models;

// The closed set of user roles.
//
// Demonstrates: one Haxe `enum abstract` as the source of truth for a Rails
// enum column. `User.role` has this type and `@:railsEnum`, so RailsHx emits
// `enum :role, {member: "member", ...}` from these values. A value added here
// reaches the Rails model, and a `switch` that forgets it stops compiling.
// Type safety: `Role.Owner` does not exist, so it is a compile error in a
// query, a form, a test, or a comparison. A plain String is not a `Role`
// either: `role == "admin"` and `User.where({role: "admin"})` do not compile.
// Try it: add `var Owner = "owner";` below and recompile. Haxe fails with
// `Unmatched patterns: Owner` at the `switch` in `User.roleLabel`.
// IntelliSense: editors should complete the four values after `Role.`, and
// after a bare `switch (user.role) { case `.
// Ruby/Rails output: no Ruby type. Each value is the Rails enum name, and
// Rails reads the attribute back as that same String.
enum abstract Role(String) {
	var Member = "member";
	var Admin = "admin";
	var Maintainer = "maintainer";
	var Guest = "guest";

	// The explicit way out to text, for an HTML `value` attribute. It is a
	// method and not a `to String` conversion on purpose: an implicit
	// conversion would let `role == "admn"` compile and always be false.
	// `inline` erases the call, so generated Ruby reads `user.role`.
	public inline function toString():String {
		return this;
	}
}

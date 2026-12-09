package test_haxe.models;

import models.Role;
import models.User;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

// Haxe-authored Rails model test for the `Role` enum column.
//
// Demonstrates: a `@:railsEnum` column typed as a Haxe enum abstract, used in
// typed create attributes, a typed `where`, and model helpers.
// Type safety: `role: Admin` and `User.where({role: Admin})` only accept a
// `Role`. `Role.Owner`, or the String "admin", is a compile error here, so a
// test cannot drift from the roles the model declares.
// IntelliSense: editors should complete `Role` values inside the `role:`
// attribute and the `where` criteria.
// Ruby/Rails output: `test/generated/models/user_haxe_test.rb`, where each
// `Role` value is the plain Rails enum name, such as `where(role: "admin")`.
@:railsTest("models/user_haxe_test")
class UserHaxeTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("typed role queries and helpers use the Role enum", () -> {
			var admin = User.create({
				name: "haxe role admin",
				email: "haxe-role-admin@example.test",
				role: Admin,
				password: "password123",
				passwordConfirmation: "password123"
			});
			User.create({
				name: "haxe role guest",
				email: "haxe-role-guest@example.test",
				role: Guest,
				password: "password123",
				passwordConfirmation: "password123"
			});

			equal(["haxe-role-admin@example.test"], User.where({role: Admin}).pluck(User.f.email));
			equal([Role.Guest], User.where({role: Guest}).pluck(User.f.role));
			equal("Admin", admin.roleLabel());
			truthy(admin.canManageUsers());
		});
	}
}

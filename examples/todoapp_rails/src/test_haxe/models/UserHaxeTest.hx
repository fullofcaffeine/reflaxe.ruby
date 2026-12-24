package test_haxe.models;

import models.Role;
import models.Todo;
import models.User;
import rails.test.Assert.*;
import rails.test.Dsl.*;

@:railsTest("models/user_haxe_test")
class UserHaxeTest extends TodoappModelTest {
	@:railsTests
	static function define():Void {
		test("typed role queries and helpers use the Role enum", () -> {
			var admin = TodoappModelTest.createUser("haxe role admin", "haxe-role-admin@example.test", Admin);
			TodoappModelTest.createUser("haxe role guest", "haxe-role-guest@example.test", Guest);

			equal(["haxe-role-admin@example.test"], User.where({role: Admin}).pluck(User.f.email));
			equal([Role.Guest], User.where({role: Guest}).pluck(User.f.role));
			equal("Admin", admin.roleLabel());
			truthy(admin.canManageUsers());
		});

		test("openWork counts the open todos of each user", () -> {
			var busy = TodoappModelTest.createUser("haxe busy", "haxe-busy@example.test", Member);
			var calm = TodoappModelTest.createUser("haxe calm", "haxe-calm@example.test", Member);
			TodoappModelTest.createUser("haxe idle", "haxe-idle@example.test", Member);
			for (title in ["one", "two"]) {
				Todo.create({title: title, userId: busy.id});
			}
			Todo.create({title: "three", userId: calm.id});
			Todo.create({title: "done", userId: calm.id, isCompleted: true});

			// The seeds of the app can have users of their own.
			equal(["haxe busy: 2 open", "haxe calm: 1 open"], [for (line in User.openWork()) if (StringTools.startsWith(line, "haxe ")) line]);
		});
	}
}

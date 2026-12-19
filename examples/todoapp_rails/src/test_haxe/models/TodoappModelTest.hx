package test_haxe.models;

import models.Role;
import models.User;
import rails.test.ModelTestCase;

// Shared Haxe base of the todoapp's Haxe-authored model tests (`TodoHaxeTest`,
// `UserHaxeTest`).
//
// Demonstrates: tests share helpers through an ordinary Haxe base class. It
// extends `ModelTestCase`, so only tests can use it, and RailsHx emits no Ruby
// class for it. Each generated test class extends `ActiveSupport::TestCase`,
// not this class, so each function of it that a test reaches becomes a private
// method of that test's Rails class: `TodoappModelTest.createUser(...)`
// becomes `self.create_user(...)` in `test/generated/models/todo_haxe_test.rb`
// and `user_haxe_test.rb`, as a helper that the test declares itself would.
// Haxe does not inherit static functions by their short name, so a test names
// the class; the generated Ruby does not.
// Type safety: `role` is a `Role`, so a test cannot pass a role that the
// model does not declare, and every test gets the same typed signature.
// IntelliSense: editors complete `TodoappModelTest.createUser` with its typed
// parameters.
class TodoappModelTest extends ModelTestCase {
	static function createUser(name:String, email:String, role:Role):User {
		return User.create({
			name: name,
			email: email,
			role: role,
			password: "password123",
			passwordConfirmation: "password123"
		});
	}
}

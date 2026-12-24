package test_haxe.models;

import models.Role;
import models.User;
import rails.test.ModelTestCase;

// The helpers that the model tests share. Rails gets no class for it: each test
// that uses a helper gets a private method.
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

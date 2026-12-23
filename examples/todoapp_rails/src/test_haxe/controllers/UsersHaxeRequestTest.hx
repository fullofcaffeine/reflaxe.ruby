package test_haxe.controllers;

import app.auth.UserAuth;
import devisehx.test.IntegrationHelpers;
import models.Role;
import models.User;
import rails.action_controller.Status;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestParams;
import rails.test.RequestTestCase;
import routes.Routes;

// Haxe-authored request tests for the admin user pages.
//
// Demonstrates: create, update, and destroy through typed routes and params,
// and the failed-form contract: status 422, the validation message, and the
// submitted value in the input.
// Type safety: `RequestParams.model(User.railsParamKey, {...})` accepts only
// the attributes of `User`, `password` included. In plain Rails a misspelled
// test param is dropped, and the test can pass without testing it.
// IntelliSense: editors should complete `Routes.*`, `Role.*`, and `Status.*`.
// Ruby/Rails output: an ordinary `ActionDispatch::IntegrationTest` in
// `test/generated/controllers/users_haxe_request_test.rb`.
@:railsTest("controllers/users_haxe_request_test")
class UsersHaxeRequestTest extends RequestTestCase {
	static function createUser(name:String, email:String, role:Role):User {
		return User.create({
			name: name,
			email: email,
			role: role,
			password: "password123",
			passwordConfirmation: "password123"
		});
	}

	static function signInAdmin(email:String):User {
		var admin = createUser("Haxe Admin", email, Admin);
		IntegrationHelpers.signIn(UserAuth.scope, admin);
		return admin;
	}

	@:railsTests
	static function define():Void {
		test("the page shows one bound form for each user", () -> {
			signInAdmin("users-page-admin@example.test");
			createUser("Haxe Member", "users-page-member@example.test", Maintainer);

			get(Routes.usersPath());

			assertResponse(Status.ok);
			for (text in [
				"Admin-only RailsHx user management",
				"Back to todo board",
				"Create user",
				"Save user",
				"Remove user"
			]) {
				includes(responseBody(), text);
			}
			// Rails filled the inputs from the bound record.
			includes(responseBody(), 'value="users-page-member@example.test"');
			includes(responseBody(), '<option selected="selected" value="maintainer">Maintainer</option>');
		});

		test("an admin creates a user", () -> {
			signInAdmin("users-create-admin@example.test");

			assertDifference(() -> User.count(), 1, () -> {
				post(Routes.usersPath(), {
					params: RequestParams.model(User.railsParamKey, {
						name: "New Admin",
						email: "users-create-new@example.test",
						role: Role.Admin,
						password: "password123",
						passwordConfirmation: "password123"
					})
				});
			});

			assertRedirectedTo(Routes.usersPath());
			equal([Role.Admin], User.where({email: "users-create-new@example.test"}).pluck(User.f.role));
			get(Routes.usersPath());
			includes(responseBody(), "User saved");
		});

		test("an invalid create shows the errors and keeps the submitted values", () -> {
			signInAdmin("users-invalid-admin@example.test");

			assertNoDifference(() -> User.count(), () -> {
				post(Routes.usersPath(), {
					params: RequestParams.model(User.railsParamKey, {
						name: "Second Admin",
						email: "users-invalid-admin@example.test",
						role: Role.Guest,
						password: "password123",
						passwordConfirmation: "different-password"
					})
				});
			});

			assertResponse(Status.unprocessableEntity);
			includes(responseBody(), "Could not save user");
			includes(responseBody(), "Review user details");
			includes(responseBody(), "Email has already been taken");
			includes(responseBody(), "Password confirmation doesn&#39;t match Password");
			includes(responseBody(), 'value="Second Admin"');
			includes(responseBody(), '<option selected="selected" value="guest">Guest</option>');
		});

		test("an admin updates a user", () -> {
			signInAdmin("users-update-admin@example.test");
			var member = createUser("Haxe Member", "users-update-member@example.test", Member);

			patch(Routes.userPath(member.id), {
				params: RequestParams.model(User.railsParamKey, {name: "Renamed Member", email: "users-update-renamed@example.test", role: Role.Maintainer})
			});

			assertRedirectedTo(Routes.usersPath());
			var updated = User.find(member.id);
			equal("Renamed Member", updated.name);
			equal("users-update-renamed@example.test", updated.email);
			equal(Role.Maintainer, updated.role);
			get(Routes.usersPath());
			includes(responseBody(), "User updated");
		});

		test("an invalid update shows the errors in the card of that user", () -> {
			signInAdmin("users-reject-admin@example.test");
			var member = createUser("Haxe Member", "users-reject-member@example.test", Member);

			patch(Routes.userPath(member.id), {
				params: RequestParams.model(User.railsParamKey, {name: "Rejected Name", email: "users-reject-admin@example.test", role: Role.Member})
			});

			assertResponse(Status.unprocessableEntity);
			includes(responseBody(), "Could not update user");
			includes(responseBody(), "Email has already been taken");
			includes(responseBody(), 'value="Rejected Name"');
			equal("Haxe Member", User.find(member.id).name);
		});

		test("an admin removes another user but not the own account", () -> {
			var admin = signInAdmin("users-destroy-admin@example.test");
			var member = createUser("Haxe Member", "users-destroy-member@example.test", Member);

			assertDifference(() -> User.count(), -1, () -> delete(Routes.userPath(member.id)));
			assertRedirectedTo(Routes.usersPath());
			get(Routes.usersPath());
			includes(responseBody(), "User removed");

			assertNoDifference(() -> User.count(), () -> delete(Routes.userPath(admin.id)));
			get(Routes.usersPath());
			includes(responseBody(), "Admins cannot delete their own active session");
		});

		test("a member cannot manage users", () -> {
			var member = createUser("Haxe Member", "users-denied-member@example.test", Member);
			IntegrationHelpers.signIn(UserAuth.scope, member);

			get(Routes.usersPath());
			assertRedirectedTo(Routes.todosPath());
			patch(Routes.userPath(member.id), {params: RequestParams.model(User.railsParamKey, {role: Role.Admin})});
			assertRedirectedTo(Routes.todosPath());
			equal(Role.Member, User.find(member.id).role);
		});
	}
}

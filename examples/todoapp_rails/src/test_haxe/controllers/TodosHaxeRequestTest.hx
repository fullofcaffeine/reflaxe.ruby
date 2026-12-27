package test_haxe.controllers;

import app.auth.UserAuth;
import devisehx.test.IntegrationHelpers;
import models.ChatMessage;
import models.Todo;
import models.User;
import rails.action_controller.Status;
import rails.test.ActionCableAssert.*;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;
import routes.Routes;
import shared.ChatRoomContract;
import shared.TodoRules;

@:railsTest("controllers/todos_haxe_request_test")
class TodosHaxeRequestTest extends RequestTestCase {
	// The signed-in user of each test, as `@user` in a Rails test.
	static var user:User;

	@:railsTests
	static function define():Void {
		setup(() -> {
			user = User.create({
				name: "Haxe Request User",
				email: "haxe-request@example.test",
				role: Member,
				password: "password123",
				passwordConfirmation: "password123"
			});
			IntegrationHelpers.signIn(UserAuth.scope, user);
		});

		test("signed-in users can view their board", () -> {
			assertNoDifference(() -> Todo.count(), () -> {
				get(Routes.todosPath());
				assertResponse(Status.ok);
			});
			assertSelect("h1", {text: "Typed Rails, polished Ruby."});
			includes(responseBody(), "Haxe Request User");
		});

		test("create accepts typed route and request params", () -> {
			assertDifference(() -> Todo.count(), 1, () -> {
				post(Routes.todosPath(), {
					params: params(Todo, {
						title: "from haxe request",
						priority: Urgent,
						notes: "typed request params"
					})
				});
			});

			assertRedirectedTo(Routes.todosPath());
			equal(["from haxe request"], Todo.where({userId: user.id, priority: Urgent}).pluck(Todo.f.title));
			get(Routes.todosPath());
			assertSelect("span.priority-pill.is-urgent", {text: "Urgent"});
		});

		test("invalid create re-renders the bound form with its errors", () -> {
			assertNoDifference(() -> Todo.count(), () -> {
				post(Routes.todosPath(), {
					params: params(Todo, {
						title: "   ",
						priority: High,
						notes: "kept after the failed save"
					})
				});
			});

			assertResponse(Status.unprocessableEntity);
			assertSelect("p.field-error", {text: "can't be blank"});
			includes(responseBody(), "kept after the failed save");
			assertSelect("option[selected]", {text: "High"});
		});

		// `titleProblem` is the function that the browser runs too. So this test
		// fails when the page shows another text than the browser.
		test("the server gives the title error of the shared rule", () -> {
			var tooLong = [for (_ in 0...TodoRules.titleMaximum + 1) "x"].join("");
			var problem = TodoRules.titleProblem(tooLong);
			equal("is too long (maximum is 120 characters)", problem);
			assertNoDifference(() -> Todo.count(), () -> {
				post(Routes.todosPath(), {params: params(Todo, {title: tooLong})});
			});

			assertResponse(Status.unprocessableEntity);
			assertSelect("p.field-error", {text: problem});
		});

		test("route param actions expose typed response helpers", () -> {
			Todo.create({
				title: "haxe completed route",
				notes: "typed response helper",
				isCompleted: true,
				userId: user.id
			});

			get(Routes.completedTodosPath());
			assertResponse(Status.ok);
			equal("Completed todos: haxe completed route", responseBody());

			get(Routes.filePath("docs/readme"));
			assertResponse(Status.ok);
			equal("text/plain", responseMediaType());
			equal("RailsHx file route: docs/readme\n", responseBody());
		});

		test("chat rows show the author through the typed association", () -> {
			var message = ChatMessage.create({body: "typed association row", userId: user.id});
			equal("Haxe Request User", message.user.name);
			equal(["typed association row"], user.chatMessages.pluck(ChatMessage.f.body));

			get(Routes.todosPath());
			assertResponse(Status.ok);
			includes(responseBody(), "<strong>Haxe Request User</strong>");
			includes(responseBody(), "typed association row");
		});

		test("chat create broadcasts through the typed Hotwire stream", () -> {
			assertBroadcasts(ChatRoomContract.streamName(), 1, () -> {
				// A Turbo form submit asks for a Turbo Stream. Without `as`
				// the controller takes the HTML fallback and redirects.
				post(Routes.chatMessagesPath(), {params: params(ChatMessage, {body: "typed broadcast"}), as: "turbo_stream"});
			});
			assertResponse(Status.noContent);
		});
	}
}
